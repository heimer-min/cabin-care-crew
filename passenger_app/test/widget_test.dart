import 'package:cabin_care_passenger/l10n.dart';
import 'package:cabin_care_passenger/screens/checkout_screen.dart';
import 'package:cabin_care_passenger/screens/home_screen.dart';
import 'package:cabin_care_passenger/screens/login_screen.dart';
import 'package:cabin_care_passenger/screens/rebook_screen.dart';
import 'package:cabin_care_passenger/screens/seat_screen.dart';
import 'package:cabin_care_passenger/screens/service_screen.dart';
import 'package:cabin_care_passenger/screens/ticket_screen.dart';
import 'package:cabin_care_passenger/services/passenger_repository.dart';
import 'package:cabin_care_passenger/widgets/common.dart';
import 'package:cabin_care_passenger/widgets/premium_pass.dart';
import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeRepo extends Fake implements PassengerRepository {
  _FakeRepo({this.requests = const [], this.off = Unavailable.none, this.qr});

  /// (시연 브랜치) QR 모드 시험용
  @override
  final QrSeat? qr;

  @override
  String? qrAircraftModel = 'B777-300ER';

  final List<CabinRequest> requests;
  final Unavailable off;

  @override
  Future<Unavailable> unavailable() async => off;

  @override
  final bookingsChanged = ValueNotifier<int>(0);

  @override
  String get displayName => '김테스트';

  @override
  Future<List<Booking>> myBookings() async => [_sampleBooking()];

  @override
  Future<Set<String>> takenSeats(String flightUid) async => {'1A'};

  @override
  Future<Booking> bookingById(String id) async => _sampleBooking();

  @override
  Future<List<CabinRequest>> myRequests(String bookingId) async => requests;

  @override
  void Function() watchFlight(String flightUid, void Function() onChange) => () {};

  @override
  void Function() watchRequests(String bookingId, void Function() onChange) {
    Future.microtask(onChange);
    return () {};
  }
}

Booking _sampleBooking() => Booking(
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

CabinRequest _req(String id, String item, RequestStatus status) => CabinRequest.fromJson({
      'id': id,
      'created_at': '2026-11-20T01:00:00Z',
      'updated_at': '2026-11-20T01:00:00Z',
      'flight': 'KE901',
      'flight_uid': 'KE901-20261120',
      'tail_no': 'HL8250',
      'seat': '24A',
      'category': 'drink',
      'category_label': '음료 및 다과',
      'item': item,
      'quantity': 1,
      'meal': null,
      'note': null,
      'status': status.value,
      'handled_by': status == RequestStatus.done ? '김하늘' : null,
      'items': null,
    });


Booking _cancelledBooking({String? rebookedFrom}) {
  final b = _sampleBooking(), f = b.flight!;
  return Booking(
    id: b.id, pnr: b.pnr, flightUid: b.flightUid, seat: b.seat, passengerName: b.passengerName,
    price: b.price, cancelled: false, createdAt: b.createdAt, rebookedFrom: rebookedFrom,
    flight: Flight(
      id: f.id, flightNo: f.flightNo, flightDate: f.flightDate, tailNo: f.tailNo, status: FlightStatus.cancelled,
      origin: f.origin, destination: f.destination,
      depTime: DateTime.now().add(const Duration(days: 2)), arrTime: DateTime.now().add(const Duration(days: 2, hours: 2)), price: f.price,
    ),
  );
}

class _CancelledRepo extends _FakeRepo {
  @override
  Future<Booking> bookingById(String id) async => _cancelledBooking();
  @override
  Future<List<Flight>> rebookOptions(Booking b) async => [
        Flight(
          id: 'KE901-20261121', flightNo: 'KE901', flightDate: DateTime(2026, 11, 21), tailNo: 'HL8250', status: FlightStatus.scheduled,
          origin: 'ICN', destination: 'NRT', depTime: DateTime.now().add(const Duration(days: 3)),
          arrTime: DateTime.now().add(const Duration(days: 3, hours: 2)), price: 280000,
        ),
      ];
}

Widget _app(Widget home) => ValueListenableBuilder<String>(
      valueListenable: L.lang,
      builder: (_, lang, _) => MaterialApp(
        locale: Locale(lang),
        supportedLocales: [for (final l in L.langs) Locale(l.$1)],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: home,
      ),
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L.lang.value = 'ko';
  });

  test('가격·시간·소요 시간 형식', () {
    L.lang.value = 'ko';
    expect(L.price(280000), '280,000원');
    expect(L.duration(const Duration(hours: 2, minutes: 25)), '2시간 25분');
    expect(L.date(DateTime(2026, 11, 20)), '11월 20일 (금)');
    L.lang.value = 'en';
    expect(L.price(1000), 'KRW 1,000');
    expect(L.duration(const Duration(minutes: 70)), '1h 10m');
    expect(L.date(DateTime(2026, 11, 20)), 'Nov 20 (Fri)');
    L.lang.value = 'ja';
    expect(L.date(DateTime(2026, 11, 20)), '11月20日 (金)');
    expect(L.duration(const Duration(hours: 2, minutes: 25)), '2時間25分');
  });

  test('7개 언어 모두 한국어와 동일한 문구·서비스·항목·기내식 키를 가진다', () {
    final baseKeys = L.keysOf('ko').toSet();
    for (final (code, _, _) in L.langs) {
      L.lang.value = code;
      expect(L.keysOf(code).toSet(), baseKeys, reason: '언어 $code 문구 키 일치');
      for (final c in serviceCatalog) {
        expect(L.svc(c.id).$1, isNotEmpty);
        for (final it in c.items) {
          expect(L.item(it), isNotEmpty);
        }
      }
      for (final m in mealCatalog) {
        final mt = m.textFor(code);
        expect(mt.name, isNotEmpty);
        expect(mt.about, isNotEmpty);
      }
      expect(airportCity('ICN', lang: code), isNotEmpty);
    }
  });

  testWidgets('const LangButton에서 언어를 바꾸면 확장 메뉴가 열리고 버튼 표시가 즉시 바뀐다', (tester) async {
    await tester.pumpWidget(_app(Scaffold(appBar: AppBar(backgroundColor: AppColors.navy, actions: const [LangButton()]))));

    expect(find.text('한국어'), findsOneWidget);
    expect(find.text('English'), findsNothing);

    await tester.tap(find.byType(LangButton));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();

    expect(L.lang.value, 'en');
    expect(find.text('English'), findsOneWidget);

    await tester.tap(find.byType(LangButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Japanese'));
    await tester.pumpAndSettle();

    expect(L.lang.value, 'ja');
    expect(find.text('日本語'), findsOneWidget);

    await tester.tap(find.byType(LangButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Korean'));
    await tester.pumpAndSettle();

    expect(L.lang.value, 'ko');
    expect(find.text('한국어'), findsOneWidget);
  });

  testWidgets('언어 버튼은 첫 화면에만 표시되고 하위 화면에는 표시되지 않으며 선택한 언어가 반영된다', (tester) async {
    final repo = _FakeRepo();
    final booking = _sampleBooking();

    await tester.pumpWidget(_app(HomeScreen(repo: repo)));
    await tester.pumpAndSettle();
    expect(find.byType(LangButton), findsOneWidget);

    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => Column(children: [
            Expanded(child: LoginScreen(repo: repo)),
            TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => ServiceScreen(repo: repo, booking: booking)),
              ),
              child: const Text('open-service'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => CheckoutScreen(repo: repo, flight: booking.flight!, seat: '24A')),
              ),
              child: const Text('open-checkout'),
            ),
          ]),
        ),
      ),
    );

    expect(find.text('즐거운 여행의 시작'), findsOneWidget);
    expect(find.byType(LangButton), findsOneWidget);

    await tester.tap(find.text('open-service'));
    await tester.pumpAndSettle();

    expect(find.byType(LangButton), findsNothing);
    expect(find.text('무엇을 도와드릴까요?'), findsOneWidget);
    expect(find.text('⚠️ 긴급한 상황인가요?'), findsOneWidget);

    // 음료 타일을 눌러 시트에서 '요청 추가' 버튼과 추가 후 '선택한 요청 1건' 확인
    await tester.tap(find.text('음료 및 다과'));
    await tester.pumpAndSettle();
    expect(find.text('요청 추가'), findsOneWidget);
    await tester.tap(find.text('생수'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('요청 추가'));
    await tester.pumpAndSettle();
    expect(find.text('선택한 요청 1건'), findsOneWidget);

    // 첫 화면으로 돌아가 일본어로 전환 시 하위 화면에서도 일본어가 반영됨
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(LangButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Japanese'));
    await tester.pumpAndSettle();
    expect(find.text('快適な空の旅へ'), findsOneWidget);

    await tester.tap(find.text('open-checkout'));
    await tester.pumpAndSettle();
    expect(find.byType(LangButton), findsNothing);
    expect(find.text('ご予約内容の確認'), findsOneWidget);
    expect(find.text('KRW 280,000'), findsOneWidget);
  });

  testWidgets('좌석 선택 화면에 기수·창가·통로 안내와 선택한 좌석 위치가 표시된다', (tester) async {
    final repo = _FakeRepo();
    final flight = _sampleBooking().flight!;

    await tester.pumpWidget(_app(SeatScreen(repo: repo, flight: flight)));
    await tester.pumpAndSettle();

    expect(find.text('▲ 앞쪽 (기수)'), findsOneWidget);
    expect(find.text('🪟 창가'), findsOneWidget);
    expect(find.text('통로'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('좌석 2A'));
    await tester.pumpAndSettle();
    expect(find.text('좌석 2A (창가) · 840,000원'), findsOneWidget);
  });

  test('(시연) 좌석 QR 주소 읽기', () {
    final q = QrSeat.fromUri(Uri.parse('http://x/?tail=hl8250&seat=30c'));
    expect(q?.tail, 'HL8250');
    expect(q?.seat, '30C');
    expect(QrSeat.fromUri(Uri.parse('http://x/?tail=HL8250')), isNull);
    expect(QrSeat.fromUri(Uri.parse('http://x/?tail=HL8250&seat=ZZ')), isNull);
  });

  testWidgets('(시연) QR 모드 첫 화면: 배너·언어 버튼·탑승권(요청 버튼 포함), 예약 변경·취소·뒤로 없음', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 748 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final repo = _FakeRepo(qr: const QrSeat('HL8250', '24A'));
    await tester.pumpWidget(_app(TicketScreen(repo: repo, bookingId: 'qr')));
    await tester.pumpAndSettle();
    expect(find.byType(LangButton), findsOneWidget);
    expect(find.byType(PremiumPass), findsOneWidget);
    expect(find.text('김테스트'), findsOneWidget);
    expect(find.text('ECONOMY CLASS'), findsOneWidget);
    expect(find.text('기내 서비스 요청'), findsOneWidget);
    expect(find.text('예약 취소'), findsNothing);
    expect(find.byType(BackButton), findsNothing);
    // 티켓 비율 1.80 고정, 화면 안에 다 들어감 (스크롤 없이)
    final r = tester.getRect(find.byType(PremiumPass));
    expect(r.height / r.width, closeTo(1.8, 0.01));
    expect(r.bottom, lessThanOrEqualTo(748 - PassScreenRule.gapBottom + 0.5));
    // 티켓 안 요청 버튼을 누르면 요청 화면이 열린다 (카드 기울이기가 버튼 터치를 빼앗지 않음)
    await tester.tap(find.text('기내 서비스 요청'));
    await tester.pumpAndSettle();
    expect(find.text('무엇을 도와드릴까요?'), findsOneWidget);
  });

  for (final seat in ['1A', '8K', '30C']) {
    testWidgets('(시연) 비행 전 탑승권 $seat: 요청 버튼 꺼짐 + 안내, 작은 폰에서도 넘침 없음', (tester) async {
      tester.view.physicalSize = const Size(360 * 3, 640 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final repo = _SeatRepo(seat, FlightStatus.scheduled);
      await tester.pumpWidget(_app(TicketScreen(repo: repo, bookingId: 'qr')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('비행이 시작되면 좌석에서 기내 서비스를 요청할 수 있습니다.'), findsOneWidget);
      // 기울여도 넘침 없음
      await tester.drag(find.byType(PremiumPass), const Offset(-120, -60));
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
    });
  }

  test('(시연) 탑승권 크기 규칙: 비율 고정 · 넓은 화면은 최대 400 · 낮은 화면은 스크롤', () {
    for (final s in const [Size(360, 582), Size(390, 690), Size(820, 1042), Size(1366, 599)]) {
      final l = PassScreenRule.layout(s);
      expect(l.ticket.height / l.ticket.width, closeTo(1.8, 0.001), reason: '$s');
      expect(l.ticket.width, lessThanOrEqualTo(400));
      expect(l.scroll, isFalse);
      expect(l.top + l.ticket.height + PassScreenRule.gapBottom, lessThanOrEqualTo(s.height + 0.01));
    }
    expect(PassScreenRule.layout(const Size(748, 332)).scroll, isTrue); // 폰 가로
  });

  testWidgets('티켓 상세 내 요청은 최근 1건만 보이고 더 보기·완료된 요청 정리가 동작한다', (tester) async {
    final repo = _FakeRepo(requests: [
      _req('r3', '생수', RequestStatus.pending),
      _req('r2', '커피', RequestStatus.inProgress),
      _req('r1', '차', RequestStatus.done),
    ]);

    await tester.pumpWidget(_app(TicketScreen(repo: repo, bookingId: 'b1')));
    await tester.pumpAndSettle();

    expect(find.text('완료된 요청 정리'), findsOneWidget);
    expect(find.text('음료 및 다과 · 생수'), findsOneWidget);
    expect(find.text('음료 및 다과 · 커피'), findsNothing);
    expect(find.text('이전 요청 2개 더 보기 ▾'), findsOneWidget);

    await tester.ensureVisible(find.text('이전 요청 2개 더 보기 ▾'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('이전 요청 2개 더 보기 ▾'));
    await tester.pumpAndSettle();
    expect(find.text('음료 및 다과 · 커피'), findsOneWidget);
    expect(find.text('음료 및 다과 · 차'), findsOneWidget);
    expect(find.text('접기 ▴'), findsOneWidget);

    await tester.ensureVisible(find.text('완료된 요청 정리'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('완료된 요청 정리'));
    await tester.pumpAndSettle();
    expect(find.text('음료 및 다과 · 차'), findsNothing);
    expect(find.text('완료된 요청 정리'), findsNothing);
  });

  testWidgets('홈 티켓 카드를 누르면 카드 자리에서 티켓 화면이 커지며 열리고, 뒤로 가면 다시 줄어든다', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _FakeRepo();
    await tester.pumpWidget(_app(HomeScreen(repo: repo)));
    await tester.pumpAndSettle();

    final cardRect = tester.getRect(find.byType(TicketCard));
    await tester.tap(find.byType(TicketCard));
    await tester.pump(); // 전환 시작
    await tester.pump(const Duration(milliseconds: 120));
    // 중간: 날아가는 카드(Hero)가 있고, 티켓 화면은 아직 화면 전체가 아님
    final clip = find.ancestor(of: find.byType(TicketScreen), matching: find.byType(ClipRRect)).first;
    final mid = tester.getRect(clip);
    expect(mid.width, lessThan(390));
    expect(mid.width, greaterThanOrEqualTo(cardRect.width - 1));
    await tester.pumpAndSettle();
    expect(find.byType(TicketScreen), findsOneWidget);
    expect(find.textContaining('기내 서비스 요청'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.getRect(clip).width, lessThan(390)); // 줄어드는 중
    await tester.pumpAndSettle();
    expect(find.byType(TicketScreen), findsNothing);
    expect(find.byType(TicketCard), findsOneWidget);
  });

  testWidgets('아이폰: 티켓 화면 왼쪽 끝에서 밀면 손가락을 따라 줄어들고, 놓으면 홈으로 돌아간다', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(HomeScreen(repo: _FakeRepo())));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TicketCard));
    await tester.pumpAndSettle();
    expect(find.byType(TicketScreen), findsOneWidget);

    // 조금만 밀었다 놓으면 제자리
    final g1 = await tester.startGesture(const Offset(5, 500));
    await g1.moveBy(const Offset(40, 0));
    await g1.moveBy(const Offset(40, 0));
    await tester.pump();
    final clip = find.ancestor(of: find.byType(TicketScreen), matching: find.byType(ClipRRect)).first;
    expect(tester.getRect(clip).height, lessThan(844)); // 손가락을 따라 줄어드는 중
    await g1.up();
    await tester.pumpAndSettle();
    expect(find.byType(TicketScreen), findsOneWidget);

    // 절반 넘게 밀면 홈으로
    final g2 = await tester.startGesture(const Offset(5, 500));
    for (var i = 0; i < 10; i++) {
      await g2.moveBy(const Offset(25, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g2.up();
    await tester.pumpAndSettle();
    expect(find.byType(TicketScreen), findsNothing);
    expect(find.byType(TicketCard), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  test('결항된 항공편 티켓은 결항 배지이고, 날짜가 지나기 전에는 예정 목록에 남는다', () {
    final b = _sampleBooking();
    final f = b.flight!;
    final cancelled = Booking(
      id: b.id, pnr: b.pnr, flightUid: b.flightUid, seat: b.seat, passengerName: b.passengerName,
      price: b.price, cancelled: false, createdAt: b.createdAt,
      flight: Flight(
        id: f.id, flightNo: f.flightNo, flightDate: f.flightDate, tailNo: f.tailNo, status: FlightStatus.cancelled,
        origin: f.origin, destination: f.destination, depTime: DateTime.now().add(const Duration(days: 2)),
        arrTime: DateTime.now().add(const Duration(days: 2, hours: 2)), price: f.price,
      ),
    );
    expect(TicketState.of(cancelled), TicketState.flightCancelled);
    expect(TicketState.showsUpcoming(cancelled), isTrue);
    expect(cancelled.flight!.bookable, isFalse);
    expect(L.t('sFlightCancelled'), '결항');
  });

  testWidgets('결항 티켓: 다른 편으로 변경 버튼과 예약 취소, 변경 화면은 같은 노선 편을 추가 요금 없이 보여 준다', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(TicketScreen(repo: _CancelledRepo(), bookingId: 'b1')));
    await tester.pumpAndSettle();
    expect(find.text('결항된 항공편입니다. 다른 편으로 변경하거나 예약을 취소할 수 있습니다.'), findsOneWidget);
    expect(find.text('예약 취소'), findsOneWidget);
    await tester.tap(find.text('다른 편으로 변경'));
    await tester.pumpAndSettle();
    expect(find.byType(RebookScreen), findsOneWidget);
    expect(find.text('변경할 항공편을 선택해 주세요'), findsOneWidget);
    expect(find.text('추가 요금 없음'), findsOneWidget);
  });

  testWidgets('품절 항목은 품절 표시로 고를 수 없고, 제공 안 하는 기내식은 안내가 덮인다', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _FakeRepo(off: const Unavailable(items: {'drink|커피'}, meals: {'첫 번째 식사 · 비빔밥'}));
    await tester.pumpWidget(_app(ServiceScreen(repo: repo, booking: _sampleBooking())));
    await tester.pumpAndSettle();
    await tester.tap(find.text('음료 및 다과'));
    await tester.pumpAndSettle();
    expect(find.text('품절'), findsOneWidget);
    await tester.tap(find.text('커피'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('요청 추가'));
    await tester.pumpAndSettle();
    expect(find.text('선택한 요청 1건'), findsNothing); // 품절이라 담기지 않음
    Navigator.of(tester.element(find.text('요청 추가'))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('기내식 문의'));
    await tester.pumpAndSettle();
    expect(find.text('오늘 제공하지 않습니다'), findsOneWidget);
  });
}

class _SeatRepo extends _FakeRepo {
  _SeatRepo(this.seat, this.status) : super(qr: QrSeat('HL8250', seat));
  final String seat;
  final FlightStatus status;
  @override
  Future<Booking> bookingById(String id) async {
    final b = _sampleBooking(), f = b.flight!;
    return Booking(
      id: 'qr-$seat', pnr: 'KF7Q2M', flightUid: b.flightUid, seat: seat, passengerName: 'Emma MARTIN', price: 0, cancelled: false, createdAt: b.createdAt,
      flight: Flight(id: f.id, flightNo: f.flightNo, flightDate: f.flightDate, tailNo: f.tailNo, status: status, origin: 'ICN', destination: 'CDG',
          depTime: DateTime.utc(2026, 11, 27, 3, 5), arrTime: DateTime.utc(2026, 11, 27, 17, 35), price: 0),
    );
  }
}
