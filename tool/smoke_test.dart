// 서버 점검 스크립트 (v2.2): 프로젝트 폴더에서  dart run tool/smoke_test.dart
// 테스트 기체 HLTEST · 편명 ZZ901 로 비행을 시작해서
//   실시간 구독 → 예전 방식 요청 → 여러 물품 요청(요약 칸 자동 채움) → 잘못된 품목 거절
//   → 상태 변경 → 삭제 → 비행 종료 → 다시 시작하면 시작 시각이 새로 바뀌는지
// 를 확인하고, 만든 요청은 지운다. (운항편 행은 anon 권한으로 지울 수 없어 closed 로 남는다)
// ignore_for_file: avoid_print
import 'dart:async';
import 'dart:io';

import 'package:cabin_care_crew/config.dart';
import 'package:supabase/supabase.dart';

const tail = 'HLTEST';
const flightNo = 'ZZ901';
var failed = 0;

void check(String name, bool ok, [Object? detail]) {
  print('${ok ? '✅' : '❌'} $name${ok || detail == null ? '' : '  → $detail'}');
  if (!ok) failed++;
}

Future<void> main() async {
  final db = SupabaseClient(AppConfig.supabaseUrl, AppConfig.supabaseKey);
  final now = DateTime.now();
  final date = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  final created = <String>[];

  try {
    // 1) 비행 시작 (이 기체가 다른 운항편에 연결돼 있으면 바꿔서 시작)
    final f = await db.rpc('start_flight', params: {'p_flight_no': flightNo, 'p_flight_date': date, 'p_tail_no': tail, 'p_replace': true});
    final uid = f['id'] as String;
    check('비행 시작 $uid', f['status'] == 'active', f);

    // 2) 실시간 구독
    final events = <String>[];
    final ready = Completer<void>();
    final ch = db
        .channel('smoke-$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'requests',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'flight_uid', value: uid),
          callback: (p) => events.add('${p.eventType.name}:${p.newRecord['status'] ?? ''}'),
        )
        .subscribe((s, _) {
          if (s == RealtimeSubscribeStatus.subscribed && !ready.isCompleted) ready.complete();
        });
    await ready.future.timeout(const Duration(seconds: 15));
    check('실시간 구독', true);

    // 3) 예전 방식(items 없음) 요청도 그대로 받는지
    final legacy = await db.from('requests').insert({
      'tail_no': tail, 'seat': '3A', 'category': 'drink', 'category_label': '음료 및 다과', 'item': '생수', 'quantity': 1,
      'note': '[테스트]',
    }).select().single();
    created.add(legacy['id']);
    check('예전 방식 요청 · 운항편 자동 연결', legacy['flight_uid'] == uid && legacy['flight'] == flightNo && legacy['items'] == null, legacy);

    // 4) 여러 물품 요청 → 서버가 요약 칸을 채움 (클라이언트가 보낸 요약 값은 덮어씀)
    final multi = await db.from('requests').insert({
      'tail_no': tail, 'seat': '3B', 'category': 'other', 'category_label': '아무 값', 'item': '아무 값', 'quantity': 1, 'note': '[테스트]',
      'items': [
        {'category': 'drink', 'category_label': '음료 및 다과', 'item': '커피', 'quantity': 2, 'meal': null},
        {'category': 'comfort', 'category_label': '편의용품', 'item': '담요', 'quantity': 1},
        {'category': 'meal', 'category_label': '기내식 문의', 'item': '알레르기 문의', 'quantity': 1, 'meal': '첫 번째 식사 · 비빔밥'},
      ],
    }).select().single();
    created.add(multi['id']);
    check('여러 물품: category=mixed / 여러 요청', multi['category'] == 'mixed' && multi['category_label'] == '여러 요청', multi);
    check('여러 물품: item 요약', multi['item'] == '커피 ×2 · 담요 · 알레르기 문의', multi['item']);
    check('여러 물품: quantity 1 · meal', multi['quantity'] == 1 && multi['meal'] == '첫 번째 식사 · 비빔밥', multi);

    // 5) 한 가지만 담은 요청은 예전과 같은 요약
    final single = await db.from('requests').insert({
      'tail_no': tail, 'seat': '3C', 'category': 'drink', 'category_label': 'x', 'item': 'x', 'quantity': 1, 'note': '[테스트]',
      'items': [{'category': 'comfort', 'category_label': '편의용품', 'item': '베개', 'quantity': 3, 'meal': null}],
    }).select().single();
    created.add(single['id']);
    check('한 가지: 예전 모양 그대로', single['category'] == 'comfort' && single['item'] == '베개' && single['quantity'] == 3, single);

    // 6) 긴 요약은 '… 외 N개'
    final long = await db.from('requests').insert({
      'tail_no': tail, 'seat': '3D', 'category': 'drink', 'category_label': 'x', 'item': 'x', 'quantity': 1, 'note': '[테스트]',
      'items': [for (final i in ['생수', '탄산음료', '주스', '커피', '차', '기타 음료', '담요', '베개']) {'category': i == '담요' || i == '베개' ? 'comfort' : 'drink', 'category_label': '음료', 'item': i, 'quantity': 2}],
    }).select().single();
    created.add(long['id']);
    check('긴 요약은 "… 외 N개"', long['item'] == '생수 ×2 외 7개', long['item']);

    // 7) 잘못된 품목은 거절
    Future<bool> rejected(Object items) async {
      try {
        final r = await db.from('requests').insert({
          'tail_no': tail, 'seat': '3E', 'category': 'drink', 'category_label': 'x', 'item': 'x', 'quantity': 1, 'items': items,
        }).select().single();
        created.add(r['id']);
        return false;
      } on PostgrestException {
        return true;
      }
    }
    check('거절: 수량 11', await rejected([{'category': 'drink', 'category_label': '음료', 'item': '물', 'quantity': 11}]));
    check('거절: 모르는 서비스', await rejected([{'category': 'pizza', 'category_label': '피자', 'item': '물', 'quantity': 1}]));
    check('거절: 빈 목록', await rejected([]));
    check('거절: 11가지', await rejected([for (var i = 0; i < 11; i++) {'category': 'drink', 'category_label': '음료', 'item': '물$i', 'quantity': 1}]));

    // 8) 승객은 items를 바꿀 수 없음 (상태·담당자만 변경 가능)
    try {
      await db.from('requests').update({'items': []}).eq('id', multi['id']);
      check('items 변경 막힘', false, '변경됨');
    } on PostgrestException {
      check('items 변경 막힘', true);
    }

    // 9) 상태 변경 + 실시간 이벤트
    final upd = await db.from('requests').update({'status': 'in_progress', 'handled_by': '스모크'}).eq('id', multi['id']).select().single();
    check('상태 변경', upd['status'] == 'in_progress');
    await Future<void>.delayed(const Duration(seconds: 2));
    check('실시간 이벤트 수신 (INSERT·UPDATE)', events.any((e) => e.startsWith('insert')) && events.contains('update:in_progress'), events);
    await db.removeChannel(ch);

    // 10) 비행 종료 → 다시 시작하면 시작 시각이 새로 (승객 웹이 이전 요청을 숨기는 기준)
    final before = DateTime.parse(f['started_at'] as String);
    await db.rpc('end_flight', params: {'p_id': uid});
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    final again = await db.rpc('start_flight', params: {'p_flight_no': flightNo, 'p_flight_date': date, 'p_tail_no': tail});
    check('다시 시작 → started_at 갱신', DateTime.parse(again['started_at'] as String).isAfter(before), '${f['started_at']} → ${again['started_at']}');
    final join = await db.rpc('start_flight', params: {'p_flight_no': flightNo, 'p_flight_date': date, 'p_tail_no': tail});
    check('운항 중 합류 → started_at 그대로', join['started_at'] == again['started_at']);
    await db.rpc('end_flight', params: {'p_id': uid});
  } catch (e) {
    check('예상하지 못한 오류', false, e);
  } finally {
    if (created.isNotEmpty) await db.from('requests').delete().inFilter('id', created);
    print('테스트 요청 ${created.length}건 삭제');
    await db.dispose();
  }
  print(failed == 0 ? '\n모두 통과' : '\n실패 $failed건');
  exit(failed == 0 ? 0 : 1);
}
