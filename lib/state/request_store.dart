import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase/supabase.dart' show RealtimeChannel;
import 'package:wakelock_plus/wakelock_plus.dart';

import '../config.dart';
import '../models/cabin_request.dart';
import '../services/alerts.dart';
import '../services/request_repository.dart';

enum Connection { connecting, live, offline }

enum BoardFilter {
  open('진행 중'),
  pending('접수됨'),
  inProgress('처리 중'),
  done('완료');

  const BoardFilter(this.label);
  final String label;
}

/// 승무원 보드의 상태: 요청 목록, 실시간 연결, 설정
class RequestStore extends ChangeNotifier {
  RequestStore(this._prefs, {RequestRepository? repository}) : _repo = repository ?? RequestRepository() {
    flight = _prefs.getString('flight') ?? AppConfig.defaultFlight;
    crewName = _prefs.getString('crewName') ?? '';
    soundOn = _prefs.getBool('soundOn') ?? true;
    keepAwake = _prefs.getBool('keepAwake') ?? true;
  }

  final SharedPreferences _prefs;
  final RequestRepository _repo;

  // 설정
  late String flight;
  late String crewName;
  late bool soundOn;
  late bool keepAwake;

  // 상태
  List<CabinRequest> _requests = [];
  Connection connection = Connection.connecting;
  final Set<String> freshIds = {};
  final Set<String> busyIds = {};
  String? errorMessage;

  RealtimeChannel? _channel;
  int _generation = 0;
  Timer? _retry;
  Timer? _ticker;
  bool _started = false;

  // ---------- 연결 ----------

  void start() {
    if (_started) return;
    _started = true;
    _applyWakelock();
    // '몇 분 전'과 지연 표시 갱신
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) => notifyListeners());
    connect();
  }

  Future<void> connect() async {
    _retry?.cancel();
    connection = Connection.connecting;
    notifyListeners();
    final old = _channel;
    _channel = null;
    _generation++;
    if (old != null) await _repo.unsubscribe(old);

    final gen = ++_generation; // 이전 채널에서 늦게 도착한 알림은 무시
    _channel = _repo.subscribe(
      flight: flight,
      onChange: (type, row, oldId) {
        if (gen == _generation) _apply(type, row, oldId);
      },
      onStatus: (live) {
        if (gen == _generation) _liveChanged(live);
      },
    );
    await reload();
  }

  /// 앱이 다시 화면에 나타났을 때
  void resume() {
    if (!_started) return;
    _applyWakelock();
    if (connection != Connection.live) {
      connect();
    } else {
      reload();
    }
  }

  Future<void> reload() async {
    try {
      _requests = await _repo.list(flight);
      errorMessage = null;
    } catch (e) {
      errorMessage = '요청 목록을 불러오지 못했습니다.\n네트워크 연결을 확인해 주세요.';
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
        if (row == null || row.flight != flight || _requests.any((r) => r.id == row.id)) return;
        _requests = [row, ..._requests];
        _markFresh(row.id);
        Alerts.newRequest(row, sound: soundOn);
      case ChangeType.update:
        if (row == null || row.flight != flight) return;
        final i = _requests.indexWhere((r) => r.id == row.id);
        _requests = [..._requests];
        i >= 0 ? _requests[i] = row : _requests.insert(0, row);
      case ChangeType.delete:
        _requests = _requests.where((r) => r.id != oldId).toList();
    }
    notifyListeners();
  }

  void _markFresh(String id) {
    freshIds.add(id);
    Timer(const Duration(seconds: 8), () {
      freshIds.remove(id);
      notifyListeners();
    });
  }

  // ---------- 상태 변경 ----------

  Future<void> setStatus(CabinRequest r, RequestStatus status) async {
    busyIds.add(r.id);
    notifyListeners();
    final name = crewName.trim();
    final handler = status == RequestStatus.pending ? null : (name.isEmpty ? r.handledBy : name);
    try {
      final updated = await _repo.updateStatus(r.id, status, handler);
      final i = _requests.indexWhere((x) => x.id == updated.id);
      if (i >= 0) _requests = [..._requests]..[i] = updated;
      Alerts.success();
    } catch (_) {
      errorMessage = '상태를 변경하지 못했습니다. 다시 시도해 주세요.';
    } finally {
      busyIds.remove(r.id);
      notifyListeners();
    }
  }

  // ---------- 목록 ----------

  List<CabinRequest> items(BoardFilter f) {
    int oldestFirst(CabinRequest a, CabinRequest b) => a.createdAt.compareTo(b.createdAt);
    return switch (f) {
      BoardFilter.open => _requests.where((r) => r.status != RequestStatus.done).toList()..sort(oldestFirst),
      BoardFilter.pending => _requests.where((r) => r.status == RequestStatus.pending).toList()..sort(oldestFirst),
      BoardFilter.inProgress =>
        _requests.where((r) => r.status == RequestStatus.inProgress).toList()..sort(oldestFirst),
      BoardFilter.done => _requests.where((r) => r.status == RequestStatus.done).toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt)),
    };
  }

  int count(BoardFilter f) => items(f).length;

  void clearError() {
    errorMessage = null;
    notifyListeners();
  }

  // ---------- 설정 ----------

  Future<void> changeFlight(String value) async {
    final cleaned = value.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    final next = cleaned.isEmpty ? AppConfig.defaultFlight : cleaned.substring(0, cleaned.length.clamp(0, 10));
    if (next == flight) return;
    flight = next;
    await _prefs.setString('flight', flight);
    _requests = [];
    await connect();
  }

  Future<void> setCrewName(String v) async {
    crewName = v.trim();
    await _prefs.setString('crewName', crewName);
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
    super.dispose();
  }
}
