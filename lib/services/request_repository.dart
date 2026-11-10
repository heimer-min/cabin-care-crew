import 'package:supabase/supabase.dart';

import '../config.dart';
import '../models/cabin_request.dart';

enum ChangeType { insert, update, delete }

/// Supabase 접근 (REST + Realtime). 화면 로직은 RequestStore 에 있습니다.
class RequestRepository {
  RequestRepository() : _db = SupabaseClient(AppConfig.supabaseUrl, AppConfig.supabaseKey);

  final SupabaseClient _db;

  /// 편명 + 기간(운항일 0시 ~ 다음 날 끝)의 요청. 같은 편명은 매일 운항하므로 날짜로 구분한다.
  Future<List<CabinRequest>> list(String flight, {required DateTime from, required DateTime until}) async {
    final rows = await _db
        .from('requests')
        .select()
        .eq('flight', flight)
        .gte('created_at', from.toUtc().toIso8601String())
        .lt('created_at', until.toUtc().toIso8601String())
        .order('created_at', ascending: false)
        .limit(200);
    return rows.map(CabinRequest.fromJson).toList();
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

  /// 해당 편명의 변경을 실시간으로 구독합니다.
  /// [onStatus] 는 true(구독됨) / false(끊김·오류)
  RealtimeChannel subscribe({
    required String flight,
    required void Function(ChangeType type, CabinRequest? row, String? oldId) onChange,
    required void Function(bool live) onStatus,
  }) {
    final channel = _db.channel('crew-$flight-${DateTime.now().millisecondsSinceEpoch}');
    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'requests',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'flight', value: flight),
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

/// 배치 현황에 보이는 승무원 한 명
class CrewMember {
  const CrewMember({required this.key, required this.name, this.zoneFrom, this.zoneTo});

  final String key; // 기기 id
  final String name;
  final int? zoneFrom;
  final int? zoneTo;

  bool get hasZone => zoneFrom != null || zoneTo != null;

  bool covers(int row) =>
      hasZone && (zoneFrom == null || row >= zoneFrom!) && (zoneTo == null || row <= zoneTo!);

  factory CrewMember.fromPresence(String key, Map<String, dynamic> p) => CrewMember(
        key: key,
        name: (p['name'] as String?) ?? '',
        zoneFrom: (p['from'] as num?)?.toInt(),
        zoneTo: (p['to'] as num?)?.toInt(),
      );

  Map<String, dynamic> toPayload() => {'name': name, 'from': zoneFrom, 'to': zoneTo};
}
