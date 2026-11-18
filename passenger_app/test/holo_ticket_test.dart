import 'package:cabin_care_passenger/l10n.dart';
import 'package:cabin_care_passenger/widgets/boarding_pass.dart';
import 'package:cabin_care_passenger/widgets/holo_ticket.dart';
import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Booking booking({String status = 'confirmed', String flightStatus = 'scheduled'}) => Booking.fromJson({
      'id': 'b1',
      'pnr': 'ABC234',
      'flight_uid': 'KE901-20261120',
      'seat': '24A',
      'passenger_name': '김테스트',
      'price': 280000,
      'status': status,
      'created_at': '2026-11-18T00:00:00Z',
      'flight': {
        'id': 'KE901-20261120',
        'flight_no': 'KE901',
        'flight_date': '2026-11-20',
        'tail_no': 'HL8250',
        'status': flightStatus,
        'origin': 'ICN',
        'destination': 'NRT',
        'dep_time': '2099-11-20T00:00:00Z',
        'arr_time': '2099-11-20T02:25:00Z',
        'price': 280000,
      },
    });

Widget wrap(Widget w) => MaterialApp(home: Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: w)));

void main() {
  setUp(() => L.lang.value = 'ko');

  testWidgets('홀로 티켓은 일반 탑승권 내용을 그대로 보여 주고 안내 문구가 있다', (tester) async {
    await tester.pumpWidget(wrap(HoloTicket(booking: booking())));
    expect(find.byType(BoardingPass), findsOneWidget);
    expect(find.text('24A'), findsOneWidget);
    expect(find.text('ABC234'), findsOneWidget);
    expect(find.text('✨ 카드를 손가락으로 움직여 보세요'), findsOneWidget);
  });

  testWidgets('카드를 끌면 기울어지고, 놓으면 제자리로 돌아온다', (tester) async {
    await tester.pumpWidget(wrap(HoloTicket(booking: booking())));
    Matrix4 matrix() => tester.widget<Transform>(find.descendant(of: find.byType(HoloTicket), matching: find.byType(Transform)).first).transform;
    final flat = matrix().clone();
    final g = await tester.startGesture(tester.getCenter(find.byType(BoardingPass)));
    await g.moveBy(const Offset(120, -60));
    await tester.pump();
    expect(matrix(), isNot(equals(flat)), reason: '끄는 동안 기울어져야 함');
    await g.up();
    await tester.pumpAndSettle();
    final back = matrix();
    for (var i = 0; i < 16; i++) {
      expect(back.storage[i], closeTo(flat.storage[i], 1e-6), reason: '놓으면 원래대로');
    }
  });

  // 사용자 피드백: 오른쪽→왼쪽으로 끌면 카드 오른쪽이 들려야 함 (들린 가장자리는 가까워져 중심에서 더 멀리 보임)
  Matrix4 tiltAfterDrag(WidgetTester tester) =>
      tester.widget<Transform>(find.descendant(of: find.byType(HoloTicket), matching: find.byType(Transform)).first).transform;

  testWidgets('오른쪽→왼쪽으로 끌면 오른쪽 가장자리가 들린다', (tester) async {
    await tester.pumpWidget(wrap(HoloTicket(booking: booking())));
    final g = await tester.startGesture(tester.getCenter(find.byType(BoardingPass)) + const Offset(60, 0));
    await g.moveBy(const Offset(-140, 0));
    await tester.pump();
    final m = tiltAfterDrag(tester);
    expect(MatrixUtils.transformPoint(m, const Offset(150, 0)).dx, greaterThan(150), reason: '오른쪽 끝이 가까워짐(들림)');
    expect(MatrixUtils.transformPoint(m, const Offset(-150, 0)).dx, greaterThan(-150), reason: '왼쪽 끝은 멀어짐(내려감)');
    await g.up();
  });

  testWidgets('왼쪽→오른쪽으로 끌면 왼쪽 가장자리가 들린다', (tester) async {
    await tester.pumpWidget(wrap(HoloTicket(booking: booking())));
    final g = await tester.startGesture(tester.getCenter(find.byType(BoardingPass)) - const Offset(60, 0));
    await g.moveBy(const Offset(140, 0));
    await tester.pump();
    final m = tiltAfterDrag(tester);
    expect(MatrixUtils.transformPoint(m, const Offset(-150, 0)).dx, lessThan(-150));
    expect(MatrixUtils.transformPoint(m, const Offset(150, 0)).dx, lessThan(150));
    await g.up();
  });

  testWidgets('아래→위로 끌면 아래쪽 가장자리가 들린다', (tester) async {
    await tester.pumpWidget(wrap(HoloTicket(booking: booking())));
    final g = await tester.startGesture(tester.getCenter(find.byType(BoardingPass)) + const Offset(0, 40));
    await g.moveBy(const Offset(0, -90));
    await tester.pump();
    final m = tiltAfterDrag(tester);
    expect(MatrixUtils.transformPoint(m, const Offset(0, 120)).dy, greaterThan(120));
    expect(MatrixUtils.transformPoint(m, const Offset(0, -120)).dy, greaterThan(-120));
    await g.up();
  });

  testWidgets('취소된 티켓도 문제없이 그려진다', (tester) async {
    await tester.pumpWidget(wrap(HoloTicket(booking: booking(status: 'cancelled'))));
    expect(find.text('취소됨'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('세로 ListView 안에서도 카드를 위아래로 끌면 스크롤 대신 카드가 기울고, 카드 밖을 끌면 스크롤된다', (tester) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            controller: scroll,
            padding: const EdgeInsets.all(16),
            children: [
              HoloTicket(booking: booking()),
              const SizedBox(height: 800, child: Align(alignment: Alignment.topCenter, child: Padding(padding: EdgeInsets.only(top: 24), child: Text('below-card')))),
            ],
          ),
        ),
      ),
    );

    // 카드 위에서 아래→위로 끌면 스크롤은 0 유지, 아래쪽 가장자리가 들림
    final gUp = await tester.startGesture(tester.getCenter(find.byType(BoardingPass)) + const Offset(0, 40));
    await gUp.moveBy(const Offset(0, -100));
    await tester.pump();
    final mUp = tiltAfterDrag(tester);
    expect(scroll.offset, 0);
    expect(MatrixUtils.transformPoint(mUp, const Offset(0, 120)).dy, greaterThan(120));
    await gUp.up();
    await tester.pumpAndSettle();

    // 카드 위에서 위→아래로 끌면 스크롤은 0 유지, 위쪽 가장자리가 들림
    final gDown = await tester.startGesture(tester.getCenter(find.byType(BoardingPass)) - const Offset(0, 40));
    await gDown.moveBy(const Offset(0, 100));
    await tester.pump();
    final mDown = tiltAfterDrag(tester);
    expect(scroll.offset, 0);
    expect(MatrixUtils.transformPoint(mDown, const Offset(0, -120)).dy, lessThan(-120));
    await gDown.up();
    await tester.pumpAndSettle();

    // 카드 아래 영역을 아래→위로 끌면 화면 스크롤이 동작함
    await tester.drag(find.text('below-card'), const Offset(0, -150));
    await tester.pumpAndSettle();
    expect(scroll.offset, greaterThan(0));
  });
}
