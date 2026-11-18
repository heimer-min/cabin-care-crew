import 'package:cabin_care_crew/widgets/request_card.dart';
import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'cabin_request_test.dart' show row;

void main() {
  testWidgets('티켓 요청 카드는 QR 요청처럼 좌석·내용만 보이고 승객 이름·🎫 표시는 없다', (tester) async {
    final r = CabinRequest.fromJson({...row(), 'booking_id': 'b1', 'passenger_name': '김민준'});
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: RequestCard(
          request: r,
          now: r.createdAt,
          isFresh: false,
          isBusy: false,
          onTap: () {},
          onStatus: (_) {},
        ),
      ),
    ));
    expect(find.text('24A'), findsOneWidget);
    expect(find.textContaining('🎫'), findsNothing);
    expect(find.textContaining('김민준'), findsNothing);
  });
}
