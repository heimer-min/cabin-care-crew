import 'package:cabin_care_passenger/l10n.dart';
import 'package:cabin_care_passenger/screens/ai_chat_screen.dart';
import 'package:cabin_care_passenger/services/ai_client.dart';
import 'package:cabin_care_passenger/services/passenger_repository.dart';
import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// AI 대화 이어 가기 (v4.12, UI_SPEC 4.6.5) — 서버 대신 정해진 답을 주고, 앱이 보낸 앞 대화를 기록한다
class _FakeAi extends Fake implements AiClient {
  final sent = <List<Map<String, dynamic>>>[];

  static Map<String, dynamic> _line(String item, int q) =>
      {'category': 'drink', 'category_label': '음료 및 다과', 'item': item, 'quantity': q, 'meal': null};

  @override
  Future<AiAnswer> ask(String message,
      {required String lang, String? bookingId, String? tailNo, String? seat, List<Map<String, dynamic>> history = const []}) async {
    sent.add(history);
    return AiAnswer.fromJson(sent.length == 1
        ? {'reply': '커피 2잔을 요청할까요?', 'items': [_line('커피', 2)], 'needs_crew': false}
        : {'reply': '커피 1잔과 탄산음료 1개로 바꿀까요?', 'items': [_line('커피', 1), _line('탄산음료', 1)], 'needs_crew': false});
  }

  @override
  Future<AiAnswer> askStream(String message,
          {required String lang, String? bookingId, String? tailNo, String? seat, List<Map<String, dynamic>> history = const [], void Function(AiProgress p)? onProgress}) =>
      ask(message, lang: lang, bookingId: bookingId, tailNo: tailNo, seat: seat, history: history);
}

class _Repo extends Fake implements PassengerRepository {
  @override
  QrSeat? get qr => null;
}

Booking _booking() => Booking(
      id: 'b1',
      pnr: 'ABC234',
      flightUid: 'KE901-20261120',
      seat: '24A',
      passengerName: '김테스트',
      price: 280000,
      cancelled: false,
      createdAt: DateTime(2026, 11, 18),
      flight: Flight(
        id: 'KE901-20261120',
        flightNo: 'KE901',
        flightDate: DateTime(2026, 11, 20),
        tailNo: 'HL8250',
        status: FlightStatus.active,
        origin: 'ICN',
        destination: 'NRT',
        depTime: DateTime(2026, 11, 20, 9, 0),
        arrTime: DateTime(2026, 11, 20, 11, 25),
        price: 280000,
      ),
    );

void main() {
  testWidgets('앞 대화를 함께 보내고, 새 요청 카드가 나오면 이전 카드는 요청할 수 없다', (tester) async {
    L.lang.value = 'ko';
    final ai = _FakeAi();
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ko'),
      supportedLocales: [for (final l in L.langs) Locale(l.$1)],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: AiChatScreen(repo: _Repo(), ai: ai, booking: _booking()),
    ));

    Future<void> say(String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
    }

    await say('커피 두 잔 주세요');
    expect(ai.sent.first, isEmpty); // 첫 말은 앞 대화 없음
    expect(find.text(L.t('aiSendThis')), findsOneWidget);
    expect(find.text(L.t('aiReplaced')), findsNothing);

    await say('하나는 사이다로 바꿔 주세요');
    expect(ai.sent.last.map((h) => h['role']), ['user', 'assistant']);
    expect(ai.sent.last.first['text'], '커피 두 잔 주세요');
    expect((ai.sent.last.last['items'] as List).single, {'category': 'drink', 'item': '커피', 'quantity': 2, 'meal': null});
    // 마지막 카드만 [이대로 요청하기], 이전 카드는 '바뀌었습니다'
    expect(find.text(L.t('aiSendThis')), findsOneWidget);
    expect(find.text(L.t('aiReplaced')), findsOneWidget);
    expect(find.textContaining('탄산음료'), findsWidgets);
  });
}
