import 'package:supabase/supabase.dart';

import '../config.dart';
import '../models/cabin_request.dart';

enum ChangeType { insert, update, delete }

/// Supabase 접근 (REST + Realtime). 화면 로직은 RequestStore 에 있습니다.
class RequestRepository {
  RequestRepository() : _db = SupabaseClient(AppConfig.supabaseUrl, AppConfig.supabaseKey);

  final SupabaseClient _db;

  Future<List<CabinRequest>> list(String flight) async {
    final rows = await _db
        .from('requests')
        .select()
        .eq('flight', flight)
        .order('created_at', ascending: false)
        .limit(200);
    return rows.map(CabinRequest.fromJson).toList();
  }

  /// 상태 변경. handledBy 가 null 이면 담당자를 비웁니다.
  Future<CabinRequest> updateStatus(String id, RequestStatus status, String? handledBy) async {
    final row = await _db
        .from('requests')
        .update({'status': status.value, 'handled_by': handledBy})
        .eq('id', id)
        .select()
        .single();
    return CabinRequest.fromJson(row);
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
              case PostgresChangeEvent.delete:
                onChange(ChangeType.delete, null, p.oldRecord['id'] as String?);
              default:
                break;
            }
          },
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
}
