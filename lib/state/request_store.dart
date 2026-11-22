import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase/supabase.dart' show ChannelResponse, PostgrestException, RealtimeChannel;
import 'package:wakelock_plus/wakelock_plus.dart';

import 'package:cabin_core/cabin_core.dart';
import '../services/alerts.dart';
import '../services/assignment.dart';
import '../services/crew_auth.dart';
import '../services/duty_zone.dart';
import '../services/request_repository.dart';

enum Connection { connecting, live, offline }

enum BoardFilter {
  pending('접수됨'),
  inProgress('준비 중'),
  done('완료');

  const BoardFilter(this.label);
  final String label;
}

/// 접수된 채 기다리는 요청을 다시 알리는 시점(분)
const reminderMinutes = [5, 10];

/// 승무원 보드의 상태: 요청 목록, 실시간 연결, 설정
class RequestStore extends ChangeNotifier {
  RequestStore(this._prefs, {RequestRepository? repository}) : _repo = repository ?? RequestRepository() {
    // 승무원 로그인 스위치가 켜진 구성이면 계정으로 로그인 (이름은 명단에서)
    if (Flags.crewLogin) crewAuth = CrewAuth(_repo.client, _prefs);
    flight = _prefs.getString('flight') ?? AppConfig.defaultFlight;
    tailNo = _prefs.getString('tailNo') ?? AppConfig.defaultTail;
    crewName = _prefs.getString('crewName') ?? '';
    soundOn = _prefs.getBool('soundOn') ?? true;
    keepAwake = _prefs.getBool('keepAwake') ?? true;
    zoneFrom = _prefs.getInt('zoneFrom');
    zoneTo = _prefs.getInt('zoneTo');
    zoneSeats = _prefs.getString('zoneSeats');
    dutyCode = _prefs.getString('dutyCode');
    viewAll = _prefs.getBool('viewAll') ?? false;
    deviceId = _prefs.getString('deviceId') ?? _newDeviceId();
    flightDate = _loadFlightDate();
    _loadDoneCleared();
  }

  /// 저장된 출발일. 없거나 이틀 이상 지난 날짜면 오늘 (밤샘 비행은 전날 날짜를 그대로 둔다)
  DateTime _loadFlightDate() {
    final today = _dateOnly(DateTime.now());
    final saved = DateTime.tryParse(_prefs.getString('flightDate') ?? '');
    if (saved == null || today.difference(_dateOnly(saved)).inDays > 1) return today;
    return _dateOnly(saved);
  }

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  String _newDeviceId() {
    final r = Random.secure();
    final id = List.generate(12, (_) => r.nextInt(16).toRadixString(16)).join();
    _prefs.setString('deviceId', id);
    return id;
  }

  final SharedPreferences _prefs;
  final RequestRepository _repo;

  /// 승무원 로그인 (스위치가 꺼져 있으면 null → 지금처럼 이름을 직접 입력)
  CrewAuth? crewAuth;
  bool get loggedIn => crewAuth?.loggedIn ?? false;
  CrewProfile? get crewProfile => crewAuth?.profile;

  /// 앱을 열 때: 저장된 로그인 이어서
  Future<void> restoreLogin() async {
    if (crewAuth == null) return;
    await crewAuth!.restore();
    _applyProfile();
    await refreshAssignments();
  }

  Future<void> signIn(String id, String password) async {
    await crewAuth!.signIn(id, password);
    // 다른 계정이 쓰던 구역·완료 목록 숨김을 이어받지 않도록 비우고, 배치는 서버에서 다시 받는다 (v4.8)
    await _forgetLocalCrewState();
    _applyProfile();
    await refreshAssignments();
  }

  Future<void> signOut() async {
    await crewAuth?.signOut();
    assignments = const [];
    roster = const [];
    await _forgetLocalCrewState();
    _applyProfile();
  }

  /// 계정이 바뀔 때 이 기기에 남은 이전 승무원의 설정을 지움 (배정 모드에서만 — 직접 입력 구성은 그대로)
  Future<void> _forgetLocalCrewState() async {
    if (!assignedMode) return;
    await setZone(null, null);
    for (final k in _prefs.getKeys().where((k) => k.startsWith('doneClearedAt:')).toList()) {
      await _prefs.remove(k);
    }
    _doneClearedAt = null;
    freshIds.clear();
    notifyListeners();
  }

  /// 배정 모드인데 지금 연결할 내 배치가 없음 → 보드에 이전 편의 요청을 보여 주지 않는다 (v4.8)
  bool get unassigned => assignedMode && (!loggedIn || currentAssignment == null);

  // ---------- 배치 (v4 2단계) ----------

  /// 운영 페이지의 배치대로 운항편·구역이 자동으로 잡히는 모드 (로그인 구성 + 직접 입력 스위치 꺼짐)
  bool get assignedMode => crewAuth != null && !Flags.manualFlight;

  /// 내 배치 (어제~7일 뒤)
  List<CrewAssignment> assignments = const [];

  /// 지금 보드에 연결된 운항편의 내 배치
  CrewAssignment? get currentAssignment => assignments.where((a) => a.flightUid == flightUid).firstOrNull;

  /// 이 기기에서 비행 시작·종료를 할 수 있는지 (배정 모드에서는 그 편의 사무장, 사무장이 없는 편이면 배치된 누구나)
  bool get canControlFlight {
    if (!assignedMode) return true;
    final a = currentAssignment;
    return a != null && (a.isPurser || a.purserName == null);
  }

  /// 서버에서 내 배치를 다시 받아 연결. 지금 편이 아직 배치에 있고 끝나지 않았으면 그대로,
  /// 아니면 운항 중 → 가장 가까운 예정 편으로. 같은 편의 구역·기체·사무장이 바뀌었으면 알림
  Future<void> refreshAssignments() async {
    if (!assignedMode || !loggedIn) return;
    final List<CrewAssignment> list;
    try {
      list = await _repo.myAssignments();
    } catch (_) {
      return; // 네트워크가 없으면 지금 연결 그대로
    }
    final before = currentAssignment;
    assignments = list;
    final same = currentAssignment;
    final target = same != null && same.status != FlightStatus.closed ? same : CrewAssignment.pick(list, DateTime.now());
    if (target != null) {
      await _applyAssignment(target);
      if (before != null && before.flightUid == target.flightUid && before.signature != target.signature) {
        notice = '배치가 바뀌었습니다: ${target.flightNo} · ${target.zoneLabel}';
      }
    } else if (zoneFrom != null || zoneTo != null || dutyCode != null) {
      await setZone(null, null); // 배치가 빠졌으면 예전 구역도 버림
    }
    await refreshRoster();
    notifyListeners();
  }

  // ---------- 이 편의 편성 명단 (배치 현황, v4.8) ----------

  /// 운영 페이지에서 이 편에 배치한 승무원 전부 (앱을 켰는지와 상관없이)
  List<RosterMember> roster = const [];

  /// 증명사진 주소 — 경로별로 50분 동안 기억 (사원증·팀원, v4.11)
  final Map<String, (DateTime, Future<String?>)> _photoUrls = {};
  Future<String?> photoUrl(String? path) {
    if (path == null) return Future.value(null);
    final hit = _photoUrls[path];
    if (hit != null && DateTime.now().difference(hit.$1) < const Duration(minutes: 50)) return hit.$2;
    final f = _repo.photoUrl(path);
    _photoUrls[path] = (DateTime.now(), f);
    return f;
  }

  /// 내 사원증 사진 올리기 · 기본 프로필 전환 (2026-11-22) — 끝나면 명단을 다시 받아 사원증에 바로 반영
  Future<void> uploadMyPhoto(Uint8List jpg) async {
    await _repo.uploadMyPhoto(jpg);
    _photoUrls.removeWhere((k, _) => k.startsWith('self/')); // 같은 경로라 예전 주소를 잊음
    await crewAuth?.refreshProfile();
    notifyListeners();
  }

  Future<void> resetMyPhoto() async {
    await _repo.resetMyPhoto();
    _photoUrls.removeWhere((k, _) => k.startsWith('self/'));
    await crewAuth?.refreshProfile();
    notifyListeners();
  }

  /// 다른 편의 편성 명단 (내 비행 일정의 팀원, v4.10)
  Future<List<RosterMember>> rosterOf(String flightUid) => _repo.flightRoster(flightUid);

  Future<void> refreshRoster() async {
    if (!assignedMode || !loggedIn || unassigned) {
      roster = const [];
      return;
    }
    try {
      roster = await _repo.flightRoster(flightUid);
    } catch (_) {
      // 네트워크가 없으면 지난 명단 그대로
    }
  }

  /// 내 스케줄에서 다른 편을 고름
  Future<void> selectAssignment(CrewAssignment a) => _applyAssignment(a);

  Future<void> _applyAssignment(CrewAssignment a) async {
    if (a.zone != zone) await setZone(a.zoneFrom, a.zoneTo, seats: a.zoneSeats, duty: a.dutyCode);
    await changeFlight(a.flightNo, date: a.flightDate, tail: a.tailNo);
  }

  /// 로그인한 승무원의 이름을 담당자·배치 현황 이름으로
  void _applyProfile() {
    final p = crewProfile;
    crewName = p?.displayName ?? '';
    _shareMe();
    notifyListeners();
  }

  // 설정
  late String flight; // 편명 (예: KE901)
  late String tailNo; // 기체 번호 (예: HL8250) — 좌석 QR에 들어 있는 값
  late String crewName;
  late bool soundOn;
  late bool keepAwake;
  int? zoneFrom; // 담당 구역 시작 열 (null = 처음부터)
  int? zoneTo; // 담당 구역 끝 열 (null = 끝까지)
  String? zoneSeats; // 담당 좌석 문자 'ABCD' (null = 열 전체, 시연 브랜치)
  String? dutyCode; // 듀티 코드 PURSER·AP·YAL… (시연 브랜치)
  bool viewAll = false; // 전체 보기 (PURSER·AP만, UI_SPEC 7.3)

  DutyZone get zone => DutyZone(from: zoneFrom, to: zoneTo, seats: zoneSeats, duty: dutyCode);

  /// 전체 좌석 요청을 볼 수 있는 듀티인지
  bool get canViewAll => overviewDuties.contains(dutyCode);

  /// 이코노미 지원을 하는 듀티(부사무장)인지
  bool get isBackup => dutyCode == 'AP';

  /// 일반석 요청이 접수된 채 [backupMinutes]분 넘게 기다림 → AP 지원 대상
  bool needsBackup(CabinRequest r, [DateTime? now]) =>
      isBackup &&
      !zone.coversSeat(r.seat) &&
      cabinOf(r.seat) == CabinClass.economy &&
      r.status == RequestStatus.pending &&
      (now ?? DateTime.now()).difference(r.createdAt).inMinutes >= backupMinutes;

  /// 그 좌석을 맡은 듀티 코드 (전체 보기 카드 배지용)
  String? dutyOf(String seat) {
    for (final m in zoneMembers) {
      if (m.dutyCode != null && m.coversSeat(seat)) return m.dutyCode;
    }
    return null;
  }

  Future<void> setViewAll(bool v) async {
    viewAll = v;
    await _prefs.setBool('viewAll', v);
    notifyListeners();
  }
  DateTime? _doneClearedAt; // 이 시각까지 완료된 요청은 '완료' 목록에서 숨김 (이 폰에서만)
  late final String deviceId; // 배치 현황에서 이 기기를 구별하는 값
  /// 출발일 — 같은 편명은 매일 운항하므로 '편명 + 출발일'이 운항편 하나다.
  late DateTime flightDate;

  /// 운항편 id (예: KE901-20261112). 요청 목록·실시간 구독·배치 현황 모두 이 값 기준
  String get flightUid => Flight.idOf(flight, flightDate);

  /// 서버의 운항편 정보 (비행 시작 전이면 null)
  Flight? flightInfo;

  /// 이 운항편이 지금 운항 중인지 (비행 시작됨 → 승객이 요청 가능)
  bool get flightActive => flightInfo != null && flightInfo!.active;

  /// 헤더 표시용 (예: 11/12)
  String get flightDateLabel => '${flightDate.month}/${flightDate.day}';

  // 상태
  List<CabinRequest> _requests = [];
  Connection connection = Connection.connecting;
  final Set<String> freshIds = {}; // NEW 표시: 승무원이 카드를 누르거나 상태를 바꿀 때까지 유지
  final Set<String> busyIds = {};
  final Map<String, int> _reminded = {}; // 요청별로 이미 보낸 대기 알림 단계 (0, 1=5분, 2=10분)
  bool _loadedOnce = false;

  /// 화면 아래에 잠깐 보여줄 안내 (오류·충돌·승객 취소)
  String? notice;

  /// 같은 편명에 앱을 켜 둔 승무원들 (나 포함) — 배치 현황
  List<CrewMember> crew = const [];

  RealtimeChannel? _channel;
  RealtimeChannel? _crewChannel;
  int _generation = 0;
  Timer? _retry;
  Timer? _ticker;
  bool _started = false;

  // ---------- 연결 ----------

  void start() {
    if (_started) return;
    _started = true;
    _applyWakelock();
    // '몇 분 전'·지연 표시 갱신 + 대기 알림 확인
    var ticks = 0;
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      _checkReminders();
      // 1분마다 운영 페이지의 배치 변경 확인 (배정 모드)
      if (++ticks % 2 == 0) refreshAssignments();
      notifyListeners();
    });
    connect();
  }

  Future<void> connect() async {
    _retry?.cancel();
    connection = Connection.connecting;
    notifyListeners();
    final old = _channel;
    final oldCrew = _crewChannel;
    _channel = null;
    _crewChannel = null;
    if (old != null) await _repo.unsubscribe(old);
    if (oldCrew != null) await _repo.unsubscribe(oldCrew);

    final gen = ++_generation; // 이전 채널에서 늦게 도착한 알림은 무시
    _channel = _repo.subscribe(
      flightUid: flightUid,
      onChange: (type, row, oldId) {
        if (gen == _generation) _apply(type, row, oldId);
      },
      onFlight: (f) {
        if (gen != _generation) return;
        flightInfo = f; // 다른 승무원이 비행을 시작·종료함
        notifyListeners();
      },
      onStatus: (live) {
        if (gen == _generation) _liveChanged(live);
      },
    );
    _crewChannel = _repo.joinCrew(
      flight: flightUid, // 같은 운항편으로 시작한 승무원끼리
      deviceId: deviceId,
      onSync: (members) {
        if (gen != _generation) return;
        crew = members;
        notifyListeners();
      },
      onJoined: (_) {
        if (gen == _generation) _shareMe();
      },
    );
    await reload();
  }

  /// 앱이 다시 화면에 나타났을 때
  void resume() {
    if (!_started) return;
    // 관리자가 명단의 이름을 바꿨을 수 있으니 다시 받아 옴
    crewAuth?.refreshProfile().then((changed) {
      if (changed) _applyProfile();
    });
    _applyWakelock();
    refreshAssignments();
    if (connection != Connection.live) {
      connect();
    } else {
      reload();
    }
  }

  Future<void> reload() async {
    try {
      flightInfo = await _repo.getFlight(flightUid);
      final rows = await _repo.list(flightUid);
      final known = _requests.map((r) => r.id).toSet();
      // 끊긴 동안 들어온 요청은 다시 받을 때 NEW 로 표시
      final missed = _loadedOnce
          ? rows.where((r) => r.status == RequestStatus.pending && !known.contains(r.id) && inZone(r)).toList()
          : const <CabinRequest>[];
      _requests = rows;
      final now = DateTime.now();
      for (final r in rows) {
        // 처음 보는 요청은 지금 단계부터 센다 (앱을 켜자마자 밀린 알림이 한꺼번에 울리지 않도록)
        _reminded.putIfAbsent(r.id, () => _reminderLevel(r, now));
      }
      freshIds.addAll(missed.map((r) => r.id));
      if (missed.isNotEmpty) Alerts.newRequest(missed.first, sound: soundOn);
      _loadedOnce = true;
    } catch (e) {
      notice = '요청 목록을 불러오지 못했습니다.\n네트워크 연결을 확인해 주세요.';
    }
    notifyListeners();
  }

  void _liveChanged(bool live) {
    final wasOffline = connection == Connection.offline;
    connection = live ? Connection.live : Connection.offline;
    notifyListeners();
    if (live && wasOffline) reload(); // 끊긴 동안 놓친 요청 보충
    if (!live) {
      _retry?.cancel();
      _retry = Timer(const Duration(seconds: 3), connect);
    }
  }

  void _apply(ChangeType type, CabinRequest? row, String? oldId) {
    switch (type) {
      case ChangeType.insert:
        if (row == null || row.flightUid != flightUid || _requests.any((r) => r.id == row.id)) return;
        _requests = [row, ..._requests];
        _reminded[row.id] = 0;
        if (inZone(row) && !unassigned) {
          freshIds.add(row.id);
          Alerts.newRequest(row, sound: soundOn);
        }
      case ChangeType.update:
        if (row == null || row.flightUid != flightUid) return;
        final i = _requests.indexWhere((r) => r.id == row.id);
        _requests = [..._requests];
        i >= 0 ? _requests[i] = row : _requests.insert(0, row);
        if (row.status != RequestStatus.pending) freshIds.remove(row.id); // 다른 승무원이 맡음
      case ChangeType.delete:
        // 삭제 이벤트는 모든 운항편에서 오므로 내 목록에 있는 것만 처리
        final gone = _requests.where((r) => r.id == oldId).firstOrNull;
        if (gone == null) return;
        _requests = _requests.where((r) => r.id != oldId).toList();
        freshIds.remove(oldId);
        // (시연 브랜치) 비행 종료로 요청 기록이 지워질 때는 '승객이 취소' 안내를 띄우지 않음
        if (gone.status == RequestStatus.pending && inZone(gone) && flightActive) {
          notice = '${gone.seat} 승객이 요청을 취소했습니다 (${gone.item})';
        }
    }
    notifyListeners();
  }

  /// 내 이름·구역을 다른 승무원에게 알림 (배치 현황)
  void _shareMe() {
    final ch = _crewChannel;
    if (ch == null) return;
    _repo
        .trackCrew(ch, CrewMember(key: deviceId, name: crewName, zoneFrom: zoneFrom, zoneTo: zoneTo, zoneSeats: zoneSeats, dutyCode: dutyCode, uid: crewAuth?.userId))
        .catchError((_) => ChannelResponse.error);
  }

  /// 배치 현황에 보일 승무원 (v4.8): 배정 모드면 운영 페이지 명단 전부(구역도 명단 값) + 접속 여부,
  /// 아니면 예전처럼 지금 앱을 켠 승무원
  bool get rosterMode => assignedMode && roster.isNotEmpty;
  List<CrewMember> get zoneMembers {
    if (!rosterMode) return crew;
    final online = {for (final c in crew) if (c.uid != null) c.uid!};
    final me = crewAuth?.userId;
    return [
      for (final r in roster)
        CrewMember(
          key: r.userId == me ? deviceId : 'roster:${r.userId}',
          name: r.isPurser ? '${r.name} ★' : r.name,
          zoneFrom: r.zoneFrom,
          zoneTo: r.zoneTo,
          zoneSeats: r.zoneSeats,
          dutyCode: r.dutyCode,
          uid: r.userId,
          online: r.userId == me || online.contains(r.userId),
        ),
    ];
  }

  /// 서비스 대응 횟수 집계용 — 구역과 상관없이 이 운항편의 모든 요청
  List<CabinRequest> get allRequests => _requests;

  /// 카드를 눌러 확인 → NEW 표시 해제
  void acknowledge(String id) {
    if (freshIds.remove(id)) notifyListeners();
  }

  // ---------- 대기 알림 ----------

  int _reminderLevel(CabinRequest r, DateTime now) {
    if (r.status != RequestStatus.pending) return 0;
    final waited = now.difference(r.createdAt).inMinutes;
    return reminderMinutes.where((m) => waited >= m).length;
  }

  final Set<String> _backedUp = {}; // 이미 지원 알림을 보낸 요청

  void _checkReminders() {
    final now = DateTime.now();
    for (final r in _requests) {
      if (!unassigned && needsBackup(r, now) && _backedUp.add(r.id)) {
        Alerts.backup(r, backupMinutes, sound: soundOn);
      }
      if (r.status != RequestStatus.pending || !inZone(r)) continue;
      final level = _reminderLevel(r, now);
      if (level > (_reminded[r.id] ?? 0)) {
        _reminded[r.id] = level;
        Alerts.reminder(r, reminderMinutes[level - 1], sound: soundOn);
      }
    }
  }

  // ---------- 상태 변경 ----------

  /// 성공하면 바뀐 요청, 실패·충돌이면 null (사유는 [notice])
  Future<CabinRequest?> setStatus(CabinRequest r, RequestStatus to) async {
    busyIds.add(r.id);
    freshIds.remove(r.id);
    notifyListeners();
    final name = crewName.trim();
    final handler = to == RequestStatus.pending ? null : (name.isEmpty ? r.handledBy : name);
    try {
      final updated = await _repo.updateStatus(r.id, r.status, to, handler);
      if (updated == null) {
        await _resolveConflict(r);
        return null;
      }
      _replace(updated);
      Alerts.success();
      return updated;
    } catch (_) {
      notice = '상태를 변경하지 못했습니다. 다시 시도해 주세요.';
      return null;
    } finally {
      busyIds.remove(r.id);
      notifyListeners();
    }
  }

  /// 서버 상태가 이미 바뀌어 있을 때: 최신 상태를 보여주고 이유를 알림
  Future<void> _resolveConflict(CabinRequest mine) async {
    final latest = await _repo.get(mine.id);
    if (latest == null) {
      _requests = _requests.where((r) => r.id != mine.id).toList();
      notice = '${mine.seat} 승객이 이미 취소한 요청입니다.';
      return;
    }
    _replace(latest);
    final by = latest.handledBy;
    notice = latest.status == RequestStatus.inProgress && by != null && by != crewName.trim()
        ? '${latest.seat} 요청은 이미 $by 님이 준비 중입니다.'
        : '다른 승무원이 먼저 상태를 바꿨습니다. 최신 상태로 표시합니다.';
  }

  void _replace(CabinRequest row) {
    final i = _requests.indexWhere((x) => x.id == row.id);
    if (i >= 0) _requests = [..._requests]..[i] = row;
  }

  // ---------- 목록 ----------

  /// 내 구역 좌석인지 (열 + 좌석 문자). 알림·NEW 표시 기준
  bool inZone(CabinRequest r) => zone.coversSeat(r.seat);

  /// 목록에 보일 요청: 내 구역 + (AP) 지원 대상 + (PURSER·AP 전체 보기) 전부
  bool _listed(CabinRequest r) => (canViewAll && viewAll) || inZone(r) || needsBackup(r);

  bool get hasZone => zoneFrom != null || zoneTo != null;

  /// 예: YAL · 28–42열 A–D, 20–35열, 20열~
  String? get zoneLabel => hasZone || dutyCode != null ? zone.label : null;

  List<CabinRequest> items(BoardFilter f) {
    if (unassigned) return const [];
    int oldestFirst(CabinRequest a, CabinRequest b) => a.createdAt.compareTo(b.createdAt);
    final mine = _requests.where(_listed);
    return switch (f) {
      BoardFilter.pending => mine.where((r) => r.status == RequestStatus.pending).toList()..sort(oldestFirst),
      BoardFilter.inProgress => mine.where((r) => r.status == RequestStatus.inProgress).toList()..sort(oldestFirst),
      BoardFilter.done => mine
          .where((r) => r.status == RequestStatus.done && !_isCleared(r))
          .toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt)),
    };
  }

  bool _isCleared(CabinRequest r) => _doneClearedAt != null && !r.updatedAt.isAfter(_doneClearedAt!);

  int count(BoardFilter f) => items(f).length;

  void clearNotice() {
    notice = null;
    notifyListeners();
  }

  /// '완료' 목록 비우기 — 서버 데이터는 그대로, 이 폰에서만 숨긴다.
  /// 기준 시각은 서버의 updated_at 으로 잡아 폰 시계가 틀려도 정확하다. 다시 열린 요청은 다시 보인다.
  Future<void> clearDone() async {
    final done = _requests.where((r) => r.status == RequestStatus.done);
    if (done.isEmpty) return;
    _doneClearedAt = done.map((r) => r.updatedAt).reduce((a, b) => a.isAfter(b) ? a : b);
    await _prefs.setString('doneClearedAt:$flightUid', _doneClearedAt!.toUtc().toIso8601String());
    notifyListeners();
  }

  void _loadDoneCleared() {
    final s = _prefs.getString('doneClearedAt:$flightUid');
    _doneClearedAt = s == null ? null : DateTime.tryParse(s)?.toLocal();
  }

  // ---------- 설정 ----------

  static String cleanFlightNo(String v) {
    final c = v.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    return c.substring(0, c.length.clamp(0, 10));
  }

  static String cleanTailNo(String v) {
    final c = v.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9-]'), '');
    return c.substring(0, c.length.clamp(0, 10));
  }

  /// 편명·출발일·기체 번호 변경 → 목록과 구독을 새 운항편으로 다시 시작
  Future<void> changeFlight(String value, {DateTime? date, String? tail}) async {
    final cleaned = cleanFlightNo(value);
    final next = cleaned.isEmpty ? AppConfig.defaultFlight : cleaned;
    final nextDate = _dateOnly(date ?? flightDate);
    final nextTail = tail == null ? tailNo : (cleanTailNo(tail).isEmpty ? AppConfig.defaultTail : cleanTailNo(tail));
    if (nextTail != tailNo) {
      tailNo = nextTail;
      await _prefs.setString('tailNo', tailNo);
    }
    if (next == flight && nextDate == flightDate) return;
    flight = next;
    flightDate = nextDate;
    await _prefs.setString('flight', flight);
    await _prefs.setString('flightDate', flightDate.toIso8601String());
    flightInfo = null;
    _requests = [];
    crew = const [];
    freshIds.clear();
    _reminded.clear();
    _backedUp.clear();
    _loadedOnce = false;
    _loadDoneCleared();
    await connect();
  }

  // ---------- 비행 시작·종료 ----------

  /// 비행 시작 (같은 운항편이 이미 시작돼 있으면 합류). 성공하면 null, 실패하면 안내 문구.
  /// 그 기체에서 다른 운항편이 운항 중이면 [FlightBusy] 를 그대로 던진다 → 화면에서 확인 후 replace: true.
  Future<String?> startFlight({bool replace = false}) async {
    try {
      flightInfo = await _repo.startFlight(flight, flightDate, tailNo, replace: replace);
      notifyListeners();
      return null;
    } on FlightBusy {
      rethrow;
    } on PostgrestException catch (e) {
      return _flightError(e) ?? '비행을 시작하지 못했습니다. 기체 번호·편명을 확인하고 다시 시도해 주세요.';
    } catch (_) {
      return '비행을 시작하지 못했습니다. 기체 번호·편명을 확인하고 다시 시도해 주세요.';
    }
  }

  Future<String?> endFlight() async {
    try {
      flightInfo = await _repo.endFlight(flightUid);
      // (시연 브랜치) 서버가 이번 비행의 요청을 지웠으므로 이 폰의 목록도 비운다 (UI_SPEC 7.4)
      _requests = [];
      freshIds.clear();
      _reminded.clear();
      _backedUp.clear();
      notifyListeners();
      return null;
    } on PostgrestException catch (e) {
      return _flightError(e) ?? '비행을 종료하지 못했습니다. 다시 시도해 주세요.';
    } catch (_) {
      return '비행을 종료하지 못했습니다. 다시 시도해 주세요.';
    }
  }

  /// 서버가 비행 시작·종료를 거절한 이유 (UI_SPEC 6.7·4.2)
  static String? _flightError(PostgrestException e) {
    if (e.message.contains('PURSER_ONLY')) return '비행 시작·종료는 사무장이 합니다.';
    if (e.message.contains('FLIGHT_CANCELLED')) return '결항된 운항편이라 시작할 수 없습니다.';
    return null;
  }

  /// [from]–[to] 구역이 지금 접속한 다른 승무원의 구역과 겹치면 그 승무원들. 둘 다 null(전체 좌석)이면 검사 안 함.
  List<CrewMember> zoneConflicts(int? from, int? to) {
    if (from == null && to == null) return const [];
    var (a1, a2) = (from ?? 1, to ?? 999);
    if (a1 > a2) (a1, a2) = (a2, a1);
    return crew
        .where((c) => c.key != deviceId && c.hasZone)
        .where((c) => a1 <= (c.zoneTo ?? 999) && (c.zoneFrom ?? 1) <= a2)
        .toList();
  }

  /// 담당 구역 (열 번호 + 좌석 문자 + 듀티). 열이 둘 다 null 이면 전체.
  Future<void> setZone(int? from, int? to, {String? seats, String? duty}) async {
    if (from != null && to != null && from > to) (from, to) = (to, from);
    zoneFrom = from;
    zoneTo = to;
    zoneSeats = seats;
    dutyCode = duty;
    from == null ? await _prefs.remove('zoneFrom') : await _prefs.setInt('zoneFrom', from);
    to == null ? await _prefs.remove('zoneTo') : await _prefs.setInt('zoneTo', to);
    seats == null ? await _prefs.remove('zoneSeats') : await _prefs.setString('zoneSeats', seats);
    duty == null ? await _prefs.remove('dutyCode') : await _prefs.setString('dutyCode', duty);
    _shareMe();
    notifyListeners();
  }

  Future<void> setCrewName(String v) async {
    if (crewAuth != null) return; // 로그인 구성에서는 이름을 직접 바꿀 수 없음
    crewName = v.trim();
    await _prefs.setString('crewName', crewName);
    _shareMe();
    notifyListeners();
  }

  /// 앱을 켤 때 토리 인트로 영상 (2026-11-22, 기본 켬, UI_SPEC 4.2-1) — main.dart 가 같은 키를 읽음
  bool get introOn => _prefs.getBool('introOn') ?? true;
  Future<void> setIntroOn(bool v) async {
    await _prefs.setBool('introOn', v);
    notifyListeners();
  }

  Future<void> setSoundOn(bool v) async {
    soundOn = v;
    await _prefs.setBool('soundOn', v);
    notifyListeners();
  }

  Future<void> setKeepAwake(bool v) async {
    keepAwake = v;
    await _prefs.setBool('keepAwake', v);
    _applyWakelock();
    notifyListeners();
  }

  void _applyWakelock() {
    WakelockPlus.toggle(enable: keepAwake).catchError((_) {});
  }

  @override
  void dispose() {
    _retry?.cancel();
    _ticker?.cancel();
    final ch = _channel;
    if (ch != null) _repo.unsubscribe(ch);
    final crewCh = _crewChannel;
    if (crewCh != null) _repo.unsubscribe(crewCh);
    super.dispose();
  }
}
