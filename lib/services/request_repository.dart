import 'dart:typed_data';
import 'package:supabase/supabase.dart';

import 'package:cabin_core/cabin_core.dart';

import 'assignment.dart';
import 'duty_zone.dart';

enum ChangeType { insert, update, delete }

/// Supabase 접근 (REST + Realtime). 화면 로직은 RequestStore 에 있습니다.
class RequestRepository {
  // 승무원 로그인(v3.2)은 비밀번호 방식이라 PKCE 코드 보관이 필요 없다 → implicit
  RequestRepository()
      : _db = SupabaseClient(AppConfig.supabaseUrl, AppConfig.supabaseKey,
            authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit));

  final SupabaseClient _db;

  /// 같은 연결로 로그인하도록 (로그인하면 요청·실시간도 그 계정으로)
  SupabaseClient get client => _db;

  /// 운항편(예: KE901-20261112)의 요청
  Future<List<CabinRequest>> list(String flightUid) async {
    final rows = await _db
        .from('requests')
        .select()
        .eq('flight_uid', flightUid)
        .order('created_at', ascending: false)
        .limit(200);
    return rows.map(CabinRequest.fromJson).toList();
  }

  // ---------- 운항편 ----------

  Future<Flight?> getFlight(String id) async {
    final rows = await _db.from('flights').select().eq('id', id);
    return rows.isEmpty ? null : Flight.fromJson(rows.first);
  }

  /// 비행 시작 (이미 같은 운항편이면 합류). 그 기체에서 다른 운항편이 운항 중이면
  /// [FlightBusy] 를 던진다 → [replace] = true 로 다시 부르면 그 운항편을 종료하고 시작.
  Future<Flight> startFlight(String flightNo, DateTime date, String tailNo, {bool replace = false}) async {
    try {
      final row = await _db.rpc('start_flight', params: {
        'p_flight_no': flightNo,
        'p_flight_date': '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
        'p_tail_no': tailNo,
        'p_replace': replace,
      });
      return Flight.fromJson(Map<String, dynamic>.from(row as Map));
    } on PostgrestException catch (e) {
      final m = RegExp(r'TAIL_BUSY:(\S+)').firstMatch(e.message);
      if (m != null) throw FlightBusy(m.group(1)!);
      rethrow;
    }
  }

  /// 운영 페이지에서 정한 내 배치 (어제~7일 뒤, 로그인한 승무원만)
  /// 증명사진 보기용 주소 (비공개 보관함 → 1시간 서명 주소, v4.11). 못 받으면 null
  Future<String?> photoUrl(String path) async {
    try {
      return await _db.storage.from('crew-photos').createSignedUrl(path, 3600);
    } catch (_) {
      return null;
    }
  }

  /// 내 사원증 사진 올리기 (2026-11-22, 시연 브랜치) — crew-photos/self/<내 id>.jpg 에 덮어쓰고 '내 사진 쓰기'로
  Future<void> uploadMyPhoto(Uint8List jpg) async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) throw StateError('NOT_LOGGED_IN');
    await _db.storage.from('crew-photos').uploadBinary('self/$uid.jpg', jpg, fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'));
    await _db.rpc('set_my_photo', params: {'p_mode': 'uploaded'});
  }

  /// 기본 프로필로 되돌리기: 올린 사진 파일을 지우고 사원증은 실루엣으로 (2026-11-22, 사용자 결정 — 전환이 아니라 초기화)
  Future<void> resetMyPhoto() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) throw StateError('NOT_LOGGED_IN');
    await _db.rpc('set_my_photo', params: {'p_mode': 'default'});
    try {
      await _db.storage.from('crew-photos').remove(['self/$uid.jpg']);
    } catch (_) {} // 파일이 이미 없어도 기본 프로필로는 바뀜
  }

  /// 이 편에 배치된 승무원 전부 (운영 페이지 편성, v4.8)
  Future<List<RosterMember>> flightRoster(String flightUid) async {
    final rows = await _db.rpc('flight_crew_roster', params: {'p_flight_uid': flightUid}) as List;
    return rows.map((e) => RosterMember.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<List<CrewAssignment>> myAssignments() async {
    final rows = await _db.rpc('my_assignments') as List;
    return rows.map((e) => CrewAssignment.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<Flight?> endFlight(String id) async {
    final row = await _db.rpc('end_flight', params: {'p_id': id});
    return row == null ? null : Flight.fromJson(Map<String, dynamic>.from(row as Map));
  }

  Future<CabinRequest?> get(String id) async {
    final rows = await _db.from('requests').select().eq('id', id);
    return rows.isEmpty ? null : CabinRequest.fromJson(rows.first);
  }

  /// 상태 변경. 서버의 상태가 아직 [from] 일 때만 바꿉니다 (두 승무원이 동시에 누르는 경우 대비).
  /// 다른 사람이 먼저 바꿨거나 승객이 취소해서 바뀐 행이 없으면 null.
  /// handledBy 가 null 이면 담당자를 비웁니다.
  Future<CabinRequest?> updateStatus(String id, RequestStatus from, RequestStatus to, String? handledBy) async {
    final rows = await _db
        .from('requests')
        .update({'status': to.value, 'handled_by': handledBy})
        .eq('id', id)
        .eq('status', from.value)
        .select();
    return rows.isEmpty ? null : CabinRequest.fromJson(rows.first);
  }

  /// 운항편 요청의 변경과 운항편 자체(시작·종료)를 실시간으로 구독합니다.
  /// [onStatus] 는 true(구독됨) / false(끊김·오류)
  RealtimeChannel subscribe({
    required String flightUid,
    required void Function(ChangeType type, CabinRequest? row, String? oldId) onChange,
    required void Function(Flight flight) onFlight,
    required void Function(bool live) onStatus,
  }) {
    final channel = _db.channel('crew-$flightUid-${DateTime.now().millisecondsSinceEpoch}');
    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'flights',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'id', value: flightUid),
          callback: (p) {
            if (p.newRecord.isNotEmpty) onFlight(Flight.fromJson(p.newRecord));
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'requests',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'flight_uid', value: flightUid),
          callback: (p) {
            switch (p.eventType) {
              case PostgresChangeEvent.insert:
                onChange(ChangeType.insert, CabinRequest.fromJson(p.newRecord), null);
              case PostgresChangeEvent.update:
                onChange(ChangeType.update, CabinRequest.fromJson(p.newRecord), null);
              default:
                break;
            }
          },
        )
        // 필터가 걸린 구독에는 DELETE 가 오지 않아서(승객 취소), 삭제만 필터 없이 따로 받는다.
        // 삭제 이벤트에는 id 만 들어 있으므로 목록에 있는 id 인지는 RequestStore 가 판단한다.
        .onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: 'requests',
          callback: (p) => onChange(ChangeType.delete, null, p.oldRecord['id'] as String?),
        )
        .subscribe((status, _) {
          if (status == RealtimeSubscribeStatus.subscribed) {
            onStatus(true);
          } else {
            onStatus(false);
          }
        });
    return channel;
  }

  Future<void> unsubscribe(RealtimeChannel channel) => _db.removeChannel(channel);

  /// 같은 편명 승무원끼리 이름·담당 구역을 실시간으로 공유 (Supabase Presence — DB 테이블 없음).
  /// 앱을 켜 둔 승무원만 보이고, 앱을 닫으면 자동으로 빠진다.
  /// [onJoined] 는 구독이 완료될 때마다 불린다 → 그때 내 정보를 track 한다.
  RealtimeChannel joinCrew({
    required String flight,
    required String deviceId,
    required void Function(List<CrewMember> crew) onSync,
    required void Function(RealtimeChannel channel) onJoined,
  }) {
    final channel = _db.channel('crew-presence-$flight', opts: RealtimeChannelConfig(key: deviceId));
    channel
        .onPresenceSync((_) => onSync([
              for (final s in channel.presenceState())
                if (s.presences.isNotEmpty) CrewMember.fromPresence(s.key, s.presences.last.payload),
            ]))
        .subscribe((status, _) {
      if (status == RealtimeSubscribeStatus.subscribed) onJoined(channel);
    });
    return channel;
  }

  Future<void> trackCrew(RealtimeChannel channel, CrewMember me) => channel.track(me.toPayload());
}

/// 비행 시작 시 그 기체에서 다른 운항편이 이미 운항 중
class FlightBusy implements Exception {
  const FlightBusy(this.currentId);
  final String currentId;
}

/// 배치 현황에 보이는 승무원 한 명
class CrewMember {
  const CrewMember({required this.key, required this.name, this.zoneFrom, this.zoneTo, this.zoneSeats, this.dutyCode, this.uid, this.online = true});

  final String key; // 기기 id (명단에서 온 승무원은 'roster:계정 id')
  final String name;
  final String? uid; // 로그인 계정 id (로그인 구성에서만)
  final bool online; // 지금 앱을 켜 둔 승무원인지
  final int? zoneFrom;
  final int? zoneTo;
  final String? zoneSeats; // 좌석 문자 (시연 브랜치)
  final String? dutyCode;

  DutyZone get zone => DutyZone(from: zoneFrom, to: zoneTo, seats: zoneSeats, duty: dutyCode);

  bool get hasZone => zoneFrom != null || zoneTo != null;

  /// 이 승무원이 맡은 좌석인지 (구역이 없으면 아무 좌석도 맡지 않음)
  bool coversSeat(String seat) => zone.owns(seat);

  factory CrewMember.fromPresence(String key, Map<String, dynamic> p) => CrewMember(
        key: key,
        name: (p['name'] as String?) ?? '',
        zoneFrom: (p['from'] as num?)?.toInt(),
        zoneTo: (p['to'] as num?)?.toInt(),
        zoneSeats: p['seats'] as String?,
        dutyCode: p['duty'] as String?,
        uid: p['uid'] as String?,
      );

  Map<String, dynamic> toPayload() => {
        'name': name,
        'from': zoneFrom,
        'to': zoneTo,
        if (zoneSeats != null) 'seats': zoneSeats,
        if (dutyCode != null) 'duty': dutyCode,
        if (uid != null) 'uid': uid,
      };
}

/// 운영 페이지가 이 편에 배치한 승무원 한 명 (flight_crew_roster)
class RosterMember {
  const RosterMember({required this.userId, required this.crewId, required this.name, required this.isPurser, this.zoneFrom, this.zoneTo, this.employeeNo, this.photoPath, this.dutyCode, this.zoneSeats});
  final String userId;
  final String crewId;
  final String name;
  final bool isPurser;
  final int? zoneFrom;
  final int? zoneTo;
  final String? employeeNo; // v4.11
  final String? photoPath;
  final String? dutyCode; // 시연 브랜치
  final String? zoneSeats;

  DutyZone get zone => DutyZone(from: zoneFrom, to: zoneTo, seats: zoneSeats, duty: dutyCode);

  factory RosterMember.fromJson(Map<String, dynamic> j) => RosterMember(
        userId: j['user_id'] as String,
        crewId: j['crew_id'] as String,
        name: j['display_name'] as String,
        isPurser: j['is_purser'] as bool? ?? false,
        zoneFrom: (j['zone_from'] as num?)?.toInt(),
        zoneTo: (j['zone_to'] as num?)?.toInt(),
        employeeNo: j['employee_no'] as String?,
        photoPath: j['photo_path'] as String?,
        dutyCode: j['duty_code'] as String?,
        zoneSeats: j['zone_seats'] as String?,
      );
}
