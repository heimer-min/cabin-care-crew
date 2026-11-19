// 서버 점검 스크립트 (v2.2): 프로젝트 폴더에서  dart run tool/smoke_test.dart
// 테스트 기체 HLTEST · 편명 ZZ901 로 비행을 시작해서
//   실시간 구독 → 예전 방식 요청 → 여러 물품 요청(요약 칸 자동 채움) → 잘못된 품목 거절
//   → 상태 변경 → 삭제 → 비행 종료 → 다시 시작하면 시작 시각이 새로 바뀌는지
//   → (v3.0) 회원 로그인 · 티켓 사기 · 좌석 중복 막힘 · 남의 예약 안 보임 · 취소 · 티켓으로 요청(좌석 강제)
//   → (v4) 운영 관리자: 권한 · 정기 스케줄로 만들기 · 임시편 · 지연 · 기체 겹침 · 결항(판매·시작 막힘) · 변경 기록 · 삭제
//   → (v4 2단계) 승무원 배치: 승무원은 배치 불가 · 구역 겹침 막기 · 내 배치 · 사무장만 시작 · 경고 · 변경 기록
//   → (v4 3단계) 결항 예약 변경·취소 · 처리 대기 · 예매 현황 요약 · 명단 열람 기록
//   → (v4 5단계) 품절: 권한 · 누구나 읽음 · 품절 항목 요청 거절 · 다시 제공
// 를 확인하고, 만든 요청은 지운다. (운항편 행은 anon 권한으로 지울 수 없어 closed 로 남는다)
// 티켓 점검에는 회원 두 명이 필요하다. 처음 실행하면 tool/.test_accounts.json(저장소 제외)에
// 무작위 비밀번호로 테스트 회원을 만들어 두고 다음부터 그 계정으로 로그인한다.
// Supabase에서 'Confirm email'이 켜져 있으면 가입 직후 로그인이 안 되므로 꺼 두어야 한다.
// ignore_for_file: avoid_print
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cabin_core/config.dart';
import 'package:supabase/supabase.dart';

const tail = 'HLTEST';
const flightNo = 'ZZ901';
var failed = 0;

void check(String name, bool ok, [Object? detail]) {
  print('${ok ? '✅' : '❌'} $name${ok || detail == null ? '' : '  → $detail'}');
  if (!ok) failed++;
}

/// 테스트 회원 (tool/.test_accounts.json). 없으면 만들고 가입한다
String freeSeat2(List used) {
  final u = used.map((e) => e.toString()).toSet();
  for (var row = 48; row >= 10; row--) {
    if (row == 13) continue;
    for (final l in ['K', 'J', 'H', 'G', 'F', 'E', 'D', 'C', 'B', 'A']) {
      if (!u.contains('$row$l')) return '$row$l';
    }
  }
  throw StateError('빈 좌석 없음');
}

Future<SupabaseClient> member(String key) async {
  final file = File('tool/.test_accounts.json');
  final all = file.existsSync() ? Map<String, dynamic>.from(jsonDecode(file.readAsStringSync()) as Map) : <String, dynamic>{};
  if (all[key] == null) {
    final r = Random.secure();
    all[key] = {
      'email': 'smoke-$key-${r.nextInt(1 << 30).toRadixString(36)}@cabincare.test',
      'password': List.generate(20, (_) => 'abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789'[r.nextInt(56)]).join(),
    };
    file.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(all));
  }
  final acc = all[key] as Map;
  // 명령줄 스크립트에는 PKCE 코드를 보관할 저장소가 없어서 implicit 방식으로 로그인
  final c = SupabaseClient(AppConfig.supabaseUrl, AppConfig.supabaseKey,
      authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit));
  try {
    await c.auth.signInWithPassword(email: acc['email'] as String, password: acc['password'] as String);
  } on AuthException {
    final res = await c.auth.signUp(email: acc['email'] as String, password: acc['password'] as String);
    if (res.session == null) {
      throw StateError('가입은 됐지만 로그인되지 않음 → Supabase Authentication 설정에서 Confirm email을 꺼 주세요');
    }
  }
  return c;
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
    // '구독됨' 직후 잠깐은 서버 쪽 감시가 아직 붙지 않아 첫 INSERT를 놓칠 수 있다 → 1초 기다린 뒤 시작
    await Future<void>.delayed(const Duration(seconds: 1));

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

    // 6) 긴 요약은 '… 외 N개' — 운영 페이지에서 품절로 해 둔 항목은 빼고 8개를 고름 (테스트 중인 품절 상태에 흔들리지 않게)
    final soldOut = {for (final r in await db.from('catalog_status').select('kind, category, name')) '${r['category']}|${r['name']}'};
    const comfort = {'담요', '베개', '안대', '귀마개'};
    final eight = ['생수', '탄산음료', '주스', '커피', '차', '기타 음료', '담요', '베개', '안대', '귀마개']
        .where((i) => !soldOut.contains('${comfort.contains(i) ? 'comfort' : 'drink'}|$i'))
        .take(8)
        .toList();
    final long = await db.from('requests').insert({
      'tail_no': tail, 'seat': '3D', 'category': 'drink', 'category_label': 'x', 'item': 'x', 'quantity': 1, 'note': '[테스트]',
      'items': [for (final i in eight) {'category': comfort.contains(i) ? 'comfort' : 'drink', 'category_label': '음료', 'item': i, 'quantity': 2}],
    }).select().single();
    created.add(long['id']);
    check('긴 요약은 "… 외 N개"', long['item'] == '${eight.first} ×2 외 7개', long['item']);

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

    // 9-1) (v3.0) 회원 · 티켓 ------------------------------------------------
    final a = await member('a');
    final b = await member('b');
    check('테스트 회원 로그인 (A·B)', a.auth.currentUser != null && b.auth.currentUser != null);
    try {
      // 예정된 운항편(노선 ZZ801) 중 가장 가까운 것
      final sched = await db.from('flights').select().eq('flight_no', 'ZZ801').eq('status', 'scheduled').order('flight_date', ascending: true).limit(1);
      check('예정 운항편 ZZ801 있음 (노선으로 만든 것)', sched.isNotEmpty);
      if (sched.isNotEmpty) {
        final sid = sched.first['id'] as String;
        Future<Set<String>> taken(String id) async => {for (final s in await db.rpc('taken_seats', params: {'p_flight_uid': id}) as List) s.toString()};
        String freeSeat(Set<String> used) {
          for (var row = 40; row <= 48; row++) {
            for (final l in ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'J', 'K']) {
              if (!used.contains('$row$l')) return '$row$l';
            }
          }
          throw StateError('빈 좌석 없음');
        }
        final seat = freeSeat(await taken(sid));
        final t = await a.rpc('book_ticket', params: {'p_flight_uid': sid, 'p_seat': seat, 'p_name': '스모크 A'});
        final pnrOk = RegExp(r'^[A-Z0-9]{6}$').hasMatch(t['pnr'] as String);
        check('티켓 사기 ($sid $seat, 예약번호 ${t['pnr']})', pnrOk && t['status'] == 'confirmed' && t['price'] == 1000, t);
        check('팔린 좌석 목록에 보임 (비회원도)', (await taken(sid)).contains(seat));

        Future<String> err(Future<Object?> Function() f) async {
          try {
            await f();
            return '성공해 버림';
          } on PostgrestException catch (e) {
            return e.message;
          }
        }
        check('같은 좌석 다시 사기 → SEAT_TAKEN', (await err(() => b.rpc('book_ticket', params: {'p_flight_uid': sid, 'p_seat': seat, 'p_name': '스모크 B'}))).contains('SEAT_TAKEN'));
        check('없는 좌석(13A) → BAD_SEAT', (await err(() => a.rpc('book_ticket', params: {'p_flight_uid': sid, 'p_seat': '13A', 'p_name': '스모크 A'}))).contains('BAD_SEAT'));
        check('없는 좌석(7A) → BAD_SEAT', (await err(() => a.rpc('book_ticket', params: {'p_flight_uid': sid, 'p_seat': '7A', 'p_name': '스모크 A'}))).contains('BAD_SEAT'));
        check('비회원은 티켓을 못 삼', (await err(() => db.rpc('book_ticket', params: {'p_flight_uid': sid, 'p_seat': '48K', 'p_name': 'x'}))) != '성공해 버림');
        final seenByB = await b.from('bookings').select().eq('id', t['id']);
        check('다른 회원에게는 내 예약이 안 보임', seenByB.isEmpty);
        final mine = await a.from('bookings').select('*, flight:flights(*)').eq('id', t['id']).single();
        check('내 예약은 운항편과 함께 보임', (mine['flight'] as Map)['id'] == sid);
        final c = await a.rpc('cancel_ticket', params: {'p_id': t['id']});
        check('출발 전 취소 → cancelled, 좌석 다시 빔', c['status'] == 'cancelled' && !(await taken(sid)).contains(seat));
      }

      // 운항 중인 운항편(위의 ZZ901)에서 티켓으로 요청 → 좌석·이름은 예약 값으로 강제
      final seat2 = freeSeat2(await db.rpc('taken_seats', params: {'p_flight_uid': uid}) as List);
      final t2 = await a.rpc('book_ticket', params: {'p_flight_uid': uid, 'p_seat': seat2, 'p_name': '스모크 A'});
      final viaTicket = await a.from('requests').insert({
        'booking_id': t2['id'], 'seat': '1A', 'category': 'drink', 'category_label': '음료 및 다과', 'item': '생수', 'quantity': 1, 'note': '[테스트]',
        'items': [{'category': 'drink', 'category_label': '음료 및 다과', 'item': '생수', 'quantity': 1}],
      }).select().single();
      created.add(viaTicket['id']);
      check('티켓으로 요청: 좌석·운항편은 예약 값으로, 탑승객 이름은 요청에 복사하지 않음(v4 3단계)',
          viaTicket['seat'] == seat2 && viaTicket['flight_uid'] == uid && viaTicket['tail_no'] == tail && viaTicket['passenger_name'] == null, viaTicket);
      try {
        final r = await b.from('requests').insert({
          'booking_id': t2['id'], 'seat': '1A', 'category': 'drink', 'category_label': '음료', 'item': '물', 'quantity': 1,
        }).select().single();
        created.add(r['id']);
        check('남의 티켓으로 요청 → 거절', false, '등록됨');
      } on PostgrestException catch (e) {
        check('남의 티켓으로 요청 → 거절 (BAD_BOOKING)', e.message.contains('BAD_BOOKING'), e.message);
      }
      final qrName = await db.from('requests').insert({
        'tail_no': tail, 'seat': '3F', 'category': 'drink', 'category_label': '음료', 'item': '물', 'quantity': 1, 'note': '[테스트]', 'passenger_name': '가짜 이름',
      }).select().single();
      created.add(qrName['id']);
      check('QR 요청은 탑승객 이름을 받지 않음', qrName['passenger_name'] == null);
    } finally {
      await a.dispose();
      await b.dispose();
    }

    // 9-2) (v3.2) 승무원 로그인 명단 ------------------------------------------
    final crewFile = File('tool/.crew_accounts.json');
    if (crewFile.existsSync()) {
      final pw = (jsonDecode(crewFile.readAsStringSync()) as Map)['crew01'] as String;
      final crew = SupabaseClient(AppConfig.supabaseUrl, AppConfig.supabaseKey,
          authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit));
      final pax = await member('a');
      try {
        await crew.auth.signInWithPassword(email: 'crew01@crew.cabincare.test', password: pw);
        final mine = await crew.from('crew_profiles').select();
        check('승무원 crew01: 명단에서 자기 이름만 보임', mine.length == 1 && mine.first['crew_id'] == 'crew01', mine);
        final paxSees = await pax.from('crew_profiles').select();
        check('고객 회원은 승무원 명단에 없음(승무원 아님)', paxSees.isEmpty, paxSees);
        final anonSees = await db.from('crew_profiles').select().then((r) => r.length).catchError((_) => 0);
        check('비회원은 명단을 못 봄', anonSees == 0);
      } finally {
        await crew.dispose();
        await pax.dispose();
      }
    } else {
      print('ℹ️ tool/.crew_accounts.json 없음 → 승무원 명단 점검 건너뜀 (dart run tool/create_crew_accounts.dart)');
    }

    // 9-3) (v4) 운영 관리자: 운항편 편성 (점검용 편명 ZZ…·기체 HLTEST만) ----------------------
    final adminFile = File('tool/.admin_accounts.json');
    if (adminFile.existsSync()) {
      final pw = (jsonDecode(adminFile.readAsStringSync()) as Map)['admin01'] as String;
      final ops = SupabaseClient(AppConfig.supabaseUrl, AppConfig.supabaseKey,
          authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit));
      final pax = await member('a');
      String ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      final d1 = ymd(now.add(const Duration(days: 20))), d2 = ymd(now.add(const Duration(days: 21)));
      final tempId = 'ZZ803-${d1.replaceAll('-', '')}';
      Future<String> err(Future<Object?> Function() f) async {
        try {
          await f();
          return '(오류 없음)';
        } on PostgrestException catch (e) {
          return e.message;
        }
      }

      try {
        await ops.auth.signInWithPassword(email: 'admin01@ops.cabincare.test', password: pw);
        check('운영 관리자 admin01: 관리자 확인', await ops.rpc('is_admin') == true);
        // 권한: 비회원·고객은 운영 기능 불가
        check('비회원은 운영 함수 못 부름', (await err(() => db.rpc('admin_cancel_flight', params: {'p_id': tempId}))).contains('permission denied'));
        check('고객 회원은 운영 함수 거절 (ADMIN_ONLY)',
            (await err(() => pax.rpc('admin_generate_flights', params: {'p_from': d1, 'p_to': d2}))).contains('ADMIN_ONLY'));
        final paxRoute = await pax.from('routes').update({'price': 1}).eq('flight_no', 'ZZ801').select();
        check('고객 회원은 노선을 못 바꿈', paxRoute.isEmpty, paxRoute);
        final paxAudit = await pax.from('audit_log').select().limit(1);
        check('고객 회원은 변경 기록을 못 봄', paxAudit.isEmpty);
        // 정기 스케줄로 만들기 (ZZ801만) — 두 번째는 0편
        await ops.rpc('admin_generate_flights', params: {'p_from': d1, 'p_to': d2, 'p_flight_nos': ['ZZ801']});
        final again = await ops.rpc('admin_generate_flights', params: {'p_from': d1, 'p_to': d2, 'p_flight_nos': ['ZZ801']});
        check('정기 스케줄 다시 만들기 → 이미 있는 날짜는 건너뜀', again == 0, again);
        final gen = await db.from('flights').select().eq('id', 'ZZ801-${d1.replaceAll('-', '')}').single();
        check('ZZ801 07:00(인천) → 실제 시각 22:00Z 전날', DateTime.parse(gen['dep_time'] as String).toUtc().hour == 22, gen['dep_time']);
        // 임시편 → 지연 → 겹침 → 결항(판매·시작 막힘) → 복구 → 삭제
        await err(() => ops.rpc('admin_delete_flight', params: {'p_id': tempId})); // 전에 실패해 남은 것 정리
        final t = await ops.rpc('admin_create_flight', params: {
          'p_flight_no': 'ZZ803', 'p_date': d1, 'p_origin': 'ICN', 'p_destination': 'KIX',
          'p_dep_local': '20:00', 'p_duration_min': 110, 'p_tail': tail, 'p_price': 0,
        });
        check('임시편 만들기 $tempId', t['status'] == 'scheduled', t);
        final late = await ops.rpc('admin_update_flight', params: {
          'p_id': tempId, 'p_tail': tail, 'p_dep_local': '20:30', 'p_dep_day_offset': 0, 'p_duration_min': 110, 'p_price': 0,
        });
        check('출발 늦추기 → 원래 출발 시각은 그대로(지연 30분)',
            DateTime.parse(late['dep_time'] as String).difference(DateTime.parse(late['sched_dep_time'] as String)).inMinutes == 30, late);
        final overlap = await err(() => ops.rpc('admin_update_flight', params: {
              'p_id': tempId, 'p_tail': tail, 'p_dep_local': '07:30', 'p_dep_day_offset': 0, 'p_duration_min': 110, 'p_price': 0,
            }));
        check('같은 기체 시간 겹침 → 거절 (TAIL_OVERLAP)', overlap.contains('TAIL_OVERLAP:ZZ801'), overlap);
        final c = await ops.rpc('admin_cancel_flight', params: {'p_id': tempId});
        check('결항 처리', c['status'] == 'cancelled', c);
        check('결항편은 티켓 판매 안 함',
            (await err(() => pax.rpc('book_ticket', params: {'p_flight_uid': tempId, 'p_seat': '30A', 'p_name': '점검'}))).contains('FLIGHT_NOT_OPEN'));
        check('결항편은 비행 시작 안 됨',
            (await err(() => db.rpc('start_flight', params: {'p_flight_no': 'ZZ803', 'p_flight_date': d1, 'p_tail_no': tail}))).contains('FLIGHT_CANCELLED'));
        final r = await ops.rpc('admin_restore_flight', params: {'p_id': tempId});
        check('결항 취소 → 다시 예정', r['status'] == 'scheduled', r);
        final log = await ops.from('audit_log').select('action, actor_label').eq('target', tempId);
        check('변경 기록: 임시편 수정·결항·복구가 admin01 이름으로 남음',
            log.length >= 4 && log.every((e) => (e['actor_label'] as String).contains('admin01')), log);
        await ops.rpc('admin_delete_flight', params: {'p_id': tempId});
        final gone = await db.from('flights').select('id').eq('id', tempId);
        check('예약 없는 운항편 삭제', gone.isEmpty);
      } catch (e) {
        check('운영 관리자 점검 중 오류', false, e);
      } finally {
        await err(() => ops.rpc('admin_delete_flight', params: {'p_id': tempId}));
        await ops.dispose();
        await pax.dispose();
      }
    } else {
      print('ℹ️ tool/.admin_accounts.json 없음 → 운영 관리자 점검 건너뜀 (dart run tool/create_admin_account.dart)');
    }

    // 9-4) (v4 2단계) 승무원 배치: 사무장만 시작 · 내 배치 · 겹침 막기 (점검용 편 ZZ801만) -----------------
    final crewFile2 = File('tool/.crew_accounts.json');
    if (adminFile.existsSync() && crewFile2.existsSync()) {
      final apw = (jsonDecode(adminFile.readAsStringSync()) as Map)['admin01'] as String;
      final cpw = Map<String, dynamic>.from(jsonDecode(crewFile2.readAsStringSync()) as Map);
      SupabaseClient client() => SupabaseClient(AppConfig.supabaseUrl, AppConfig.supabaseKey,
          authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit));
      final ops = client(), c1 = client(), c2 = client();
      String ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      final d1 = ymd(now.add(const Duration(days: 3)));
      final fid = 'ZZ801-${d1.replaceAll('-', '')}';
      final made = <String>[];
      Future<String> err(Future<Object?> Function() f) async {
        try {
          await f();
          return '(오류 없음)';
        } on PostgrestException catch (e) {
          return e.message;
        }
      }

      try {
        await ops.auth.signInWithPassword(email: 'admin01@ops.cabincare.test', password: apw);
        await c1.auth.signInWithPassword(email: 'crew01@crew.cabincare.test', password: cpw['crew01'] as String);
        await c2.auth.signInWithPassword(email: 'crew02@crew.cabincare.test', password: cpw['crew02'] as String);
        final u1 = c1.auth.currentUser!.id, u2 = c2.auth.currentUser!.id;
        await ops.rpc('admin_generate_flights', params: {'p_from': d1, 'p_to': d1, 'p_flight_nos': ['ZZ801']});
        await ops.from('crew_assignments').delete().eq('flight_uid', fid); // 전에 남은 것 정리
        check('승무원은 배치를 못 만듦',
            (await err(() => c2.from('crew_assignments').insert({'flight_uid': fid, 'user_id': u2}).select())).contains('row-level security'));
        final a1 = await ops.from('crew_assignments').insert({'flight_uid': fid, 'user_id': u1, 'zone_from': 1, 'zone_to': 20}).select().single();
        final a2 = await ops.from('crew_assignments').insert({'flight_uid': fid, 'user_id': u2, 'zone_from': 21, 'zone_to': 48}).select().single();
        made.addAll([a1['id'] as String, a2['id'] as String]);
        await ops.rpc('admin_set_purser', params: {'p_flight_uid': fid, 'p_user_id': u1});
        check('같은 편 구역 겹침 → 거절 (ZONE_OVERLAP)',
            (await err(() => ops.from('crew_assignments').update({'zone_from': 15}).eq('id', a2['id']).select())).contains('ZONE_OVERLAP:crew01'));
        final mine = (await c2.rpc('my_assignments') as List).where((e) => e['flight_uid'] == fid).toList();
        check('crew02 내 배치: 21–48열, 사무장 김하늘',
            mine.length == 1 && mine.first['zone_from'] == 21 && mine.first['purser_crew_id'] == 'crew01', mine);
        check('사무장이 아니면 비행 시작 거절 (PURSER_ONLY)',
            (await err(() => c2.rpc('start_flight', params: {'p_flight_no': 'ZZ801', 'p_flight_date': d1, 'p_tail_no': tail}))).contains('PURSER_ONLY'));
        final w = await ops.rpc('admin_crew_warnings', params: {'p_from': d1, 'p_to': d1}) as List;
        check('경고 목록 받기 (운영 관리자)', w.every((e) => e['flight_uid'] != fid || e['kind'] != 'no_purser'), w);
        final log = await ops.from('audit_log').select('action, target').eq('target', '$fid · crew02');
        check('배치 변경 기록 (대상: 운항편 · 아이디)', log.isNotEmpty, log);
      } catch (e) {
        check('승무원 배치 점검 중 오류', false, e);
      } finally {
        if (made.isNotEmpty) await ops.from('crew_assignments').delete().inFilter('id', made);
        await ops.dispose();
        await c1.dispose();
        await c2.dispose();
      }
    }

    // 9-5) (v4 3단계) 결항 예약 변경·취소, 예매 현황·명단 열람 기록 (점검용 편 ZZ801만) ---------------------
    if (adminFile.existsSync()) {
      final apw = (jsonDecode(adminFile.readAsStringSync()) as Map)['admin01'] as String;
      final ops = SupabaseClient(AppConfig.supabaseUrl, AppConfig.supabaseKey,
          authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit));
      final pax = await member('a');
      String ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      final d1 = ymd(now.add(const Duration(days: 5))), d2 = ymd(now.add(const Duration(days: 6)));
      final f1 = 'ZZ801-${d1.replaceAll('-', '')}', f2 = 'ZZ801-${d2.replaceAll('-', '')}';
      String? bookingId;
      Future<String> err(Future<Object?> Function() f) async {
        try {
          await f();
          return '(오류 없음)';
        } on PostgrestException catch (e) {
          return e.message;
        }
      }

      try {
        await ops.auth.signInWithPassword(email: 'admin01@ops.cabincare.test', password: apw);
        await ops.rpc('admin_generate_flights', params: {'p_from': d1, 'p_to': d2, 'p_flight_nos': ['ZZ801']});
        await err(() => ops.rpc('admin_restore_flight', params: {'p_id': f1})); // 전에 실패해 결항으로 남은 것
        final taken1 = (await db.rpc('taken_seats', params: {'p_flight_uid': f1}) as List).map((e) => '$e').toList();
        final taken2 = (await db.rpc('taken_seats', params: {'p_flight_uid': f2}) as List).map((e) => '$e').toList();
        final s1 = freeSeat2(taken1), s2 = freeSeat2(taken2);
        final bk = await pax.rpc('book_ticket', params: {'p_flight_uid': f1, 'p_seat': s1, 'p_name': '스모크 결항'});
        bookingId = bk['id'] as String;
        // v4.7: 출발 전 예정 편끼리 승객이 직접 변경(이유 change) → 다시 원래 편으로 / v4.9: 다른 좌석 등급으로는 불가
        final ch = await pax.rpc('rebook_ticket', params: {'p_id': bookingId, 'p_flight_uid': f2, 'p_seat': s2});
        check('출발 전 예정 편끼리 변경 (승객 변경, v4.7)', ch['flight_uid'] == f2 && ch['rebook_kind'] == 'change' && ch['pnr'] == bk['pnr'], ch);
        await pax.rpc('rebook_ticket', params: {'p_id': bookingId, 'p_flight_uid': f1, 'p_seat': s1});
        check('다른 좌석 등급으로는 변경 불가 (CABIN_MISMATCH, v4.9)',
            (await err(() => pax.rpc('rebook_ticket', params: {'p_id': bookingId, 'p_flight_uid': f2, 'p_seat': '1A'}))).contains('CABIN_MISMATCH'));
        await ops.rpc('admin_cancel_flight', params: {'p_id': f1});
        check('처리 안 한 결항 티켓은 숨길 수 없음 (CANNOT_HIDE, v4.8)',
            (await err(() => pax.rpc('hide_ticket', params: {'p_id': bookingId}))).contains('CANNOT_HIDE'));
        final pending = await ops.rpc('admin_cancelled_pending') as List;
        check('결항편 처리 대기에 보임', pending.any((e) => e['flight_uid'] == f1 && (e['pending'] as int) >= 1), pending);
        final moved = await pax.rpc('rebook_ticket', params: {'p_id': bookingId, 'p_flight_uid': f2, 'p_seat': s2});
        check('결항 예약 → 다음 날 같은 노선으로 변경 (예약번호 그대로, 이유 cancel)',
            moved['flight_uid'] == f2 && moved['seat'] == s2 && moved['rebooked_from'] == f1 && moved['pnr'] == bk['pnr'] && moved['rebook_kind'] == 'cancel', moved);
        final sum = (await ops.rpc('admin_booking_summary', params: {'p_flight_uid': f2}) as List).first;
        check('예매 현황 요약: 변경해 온 예약 수', (sum['rebooked_in'] as int) >= 1, sum);
        check('고객 회원은 탑승객 명단 못 봄',
            (await err(() => pax.rpc('admin_passenger_list', params: {'p_flight_uid': f1}))).contains('ADMIN_ONLY'));
        final viewsBefore = (await ops.from('audit_log').select('id').eq('target', f1).eq('action', 'bookings.view')).length;
        final list = await ops.rpc('admin_passenger_list', params: {'p_flight_uid': f1}) as List;
        check('결항편 명단에 "변경됨 → 새 편"', list.any((e) => e['status'] == 'rebooked' && e['rebooked_to'] == f2), list);
        final viewsAfter = (await ops.from('audit_log').select('id').eq('target', f1).eq('action', 'bookings.view')).length;
        check('명단 열람은 기록하지 않음 (v4.5)', viewsAfter == viewsBefore, '$viewsBefore → $viewsAfter');
        await pax.rpc('cancel_ticket', params: {'p_id': bookingId});
        bookingId = null;
      } catch (e) {
        check('결항 예약 점검 중 오류', false, e);
      } finally {
        if (bookingId != null) await err(() => pax.rpc('cancel_ticket', params: {'p_id': bookingId}));
        await err(() => ops.rpc('admin_restore_flight', params: {'p_id': f1}));
        await ops.dispose();
        await pax.dispose();
      }
    }

    // 9-6) (v4 5단계) 품절: '기타 음료'를 잠깐 품절로 → QR 요청 거절 → 다시 제공 ------------------------------
    if (adminFile.existsSync()) {
      final apw = (jsonDecode(adminFile.readAsStringSync()) as Map)['admin01'] as String;
      final ops = SupabaseClient(AppConfig.supabaseUrl, AppConfig.supabaseKey,
          authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit));
      Future<String> err(Future<Object?> Function() f) async {
        try {
          await f();
          return '(오류 없음)';
        } on PostgrestException catch (e) {
          return e.message;
        }
      }

      Map<String, Object?> req() => {
            'tail_no': tail, 'seat': '3F', 'category': 'drink', 'category_label': '음료 및 다과', 'item': '기타 음료', 'quantity': 1, 'note': '[테스트]',
            'items': [{'category': 'drink', 'category_label': '음료 및 다과', 'item': '기타 음료', 'quantity': 1}],
          };
      // 사용자가 이미 품절로 해 둔 상태였으면 점검 뒤 그대로 되돌림
      final wasSoldOut = (await db.from('catalog_status').select().eq('kind', 'item').eq('category', 'drink').eq('name', '기타 음료')).isNotEmpty;
      try {
        await ops.auth.signInWithPassword(email: 'admin01@ops.cabincare.test', password: apw);
        final anonErr = await err(() => db.from('catalog_status').insert({'kind': 'item', 'category': 'drink', 'name': '기타 음료'}).select());
        check('비회원은 품절을 못 바꿈', anonErr.contains('permission denied') || anonErr.contains('row-level security'), anonErr);
        await ops.from('catalog_status').delete().eq('kind', 'item').eq('category', 'drink').eq('name', '기타 음료');
        await ops.from('catalog_status').insert({'kind': 'item', 'category': 'drink', 'name': '기타 음료', 'note': '[점검]'});
        final seen = await db.from('catalog_status').select().eq('name', '기타 음료');
        check('품절 목록은 누구나 읽음', seen.length == 1);
        check('품절 항목 요청 → 거절 (ITEM_UNAVAILABLE)',
            (await err(() => db.from('requests').insert(req()).select())).contains('ITEM_UNAVAILABLE:기타 음료'));
        await ops.from('catalog_status').delete().eq('kind', 'item').eq('category', 'drink').eq('name', '기타 음료');
        final okRow = await db.from('requests').insert(req()).select().single();
        created.add(okRow['id']);
        check('다시 제공하면 요청 받음', okRow['item'] == '기타 음료');
      } catch (e) {
        check('품절 점검 중 오류', false, e);
      } finally {
        await err(() => ops.from('catalog_status').delete().eq('kind', 'item').eq('category', 'drink').eq('name', '기타 음료'));
        if (wasSoldOut) await err(() => ops.from('catalog_status').insert({'kind': 'item', 'category': 'drink', 'name': '기타 음료'}));
        await ops.dispose();
      }
    }

    // 10) 비행 종료 → 다시 시작하면 시작 시각이 새로 (승객 웹이 이전 요청을 숨기는 기준)
    final before = DateTime.parse(f['started_at'] as String);
    await db.rpc('end_flight', params: {'p_id': uid});
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    final again = await db.rpc('start_flight', params: {'p_flight_no': flightNo, 'p_flight_date': date, 'p_tail_no': tail});
    check('다시 시작 → started_at 갱신', DateTime.parse(again['started_at'] as String).isAfter(before), '${f['started_at']} → ${again['started_at']}');
    final join = await db.rpc('start_flight', params: {'p_flight_no': flightNo, 'p_flight_date': date, 'p_tail_no': tail});
    check('운항 중 합류 → started_at 그대로', join['started_at'] == again['started_at']);
    await db.rpc('end_flight', params: {'p_id': uid});
  } catch (e, st) {
    check('예상하지 못한 오류', false, e);
    print(st.toString().split('\n').take(8).join('\n'));
  } finally {
    if (created.isNotEmpty) await db.from('requests').delete().inFilter('id', created);
    print('테스트 요청 ${created.length}건 삭제');
    await db.dispose();
  }
  print(failed == 0 ? '\n모두 통과' : '\n실패 $failed건');
  exit(failed == 0 ? 0 : 1);
}
