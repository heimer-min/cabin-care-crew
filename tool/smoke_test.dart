// 서버 연결 점검용 스크립트: dart run tool/smoke_test.dart
// 실시간 구독 → 테스트 요청 등록 → 상태 변경 → 이벤트 수신 확인 → 테스트 데이터 삭제
// ignore_for_file: avoid_print
import 'dart:async';

import 'package:cabin_care_crew/config.dart';
import 'package:supabase/supabase.dart';

Future<void> main() async {
  final db = SupabaseClient(AppConfig.supabaseUrl, AppConfig.supabaseKey);
  const flight = 'SMOKE';
  final events = <String>[];
  final subscribed = Completer<void>();

  final channel = db
      .channel('smoke')
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'requests',
        filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'flight', value: flight),
        callback: (p) => events.add('${p.eventType.name} ${p.newRecord['seat']} ${p.newRecord['status']}'),
      )
      .subscribe((status, err) {
        print('realtime: $status ${err ?? ''}');
        if (status == RealtimeSubscribeStatus.subscribed && !subscribed.isCompleted) subscribed.complete();
      });

  await subscribed.future.timeout(const Duration(seconds: 15));
  final row = await db.from('requests').insert({
    'flight': flight, 'seat': '3A', 'category': 'drink', 'category_label': '음료 및 다과', 'item': '생수', 'quantity': 1,
  }).select().single();
  print('insert ok: ${row['id']}');

  final list = await db.from('requests').select().eq('flight', flight);
  print('list count: ${list.length}');

  final upd = await db.from('requests').update({'status': 'in_progress', 'handled_by': '스모크'}).eq('id', row['id']).select().single();
  print('update ok: ${upd['status']} ${upd['handled_by']}');

  await Future.delayed(const Duration(seconds: 3));
  print('events: $events');

  await db.from('requests').delete().eq('flight', flight);
  await db.removeChannel(channel);
  await db.dispose();
  print('cleaned');
}
