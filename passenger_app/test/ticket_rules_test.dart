import 'package:cabin_care_passenger/widgets/common.dart';
import 'package:cabin_core/cabin_core.dart';
import 'package:flutter_test/flutter_test.dart';

// v4.7 티켓 규칙: 지연 · 예약 변경 · 내 티켓에서 삭제 · 2시간 안 출발
Booking _b({FlightStatus status = FlightStatus.scheduled, required DateTime dep, DateTime? sched, bool cancelled = false}) => Booking(
      id: 'b1',
      pnr: 'ABC234',
      flightUid: 'KE901-20261121',
      seat: '30A',
      passengerName: '김테스트',
      price: 0,
      cancelled: cancelled,
      createdAt: DateTime(2026, 11, 19),
      flight: Flight(
        id: 'KE901-20261121',
        flightNo: 'KE901',
        flightDate: DateTime(dep.year, dep.month, dep.day),
        tailNo: 'HL8250',
        status: status,
        origin: 'ICN',
        destination: 'NRT',
        depTime: dep,
        arrTime: dep.add(const Duration(minutes: 145)),
        schedDepTime: sched,
      ),
    );

void main() {
  final now = DateTime.now();

  test('지연: 예정 편이 처음 정한 출발보다 늦으면', () {
    final dep = now.add(const Duration(days: 1));
    expect(_b(dep: dep, sched: dep.subtract(const Duration(minutes: 30))).flight!.delay, const Duration(minutes: 30));
    expect(_b(dep: dep, sched: dep).flight!.delayed, isFalse);
    expect(_b(dep: dep).flight!.delayed, isFalse); // 원래 시각 모름
    expect(_b(dep: dep, sched: dep.subtract(const Duration(minutes: 30)), status: FlightStatus.active).flight!.delayed, isFalse);
  });

  test('예약 변경은 출발 전 예정 티켓만', () {
    expect(TicketState.canChange(_b(dep: now.add(const Duration(hours: 5)))), isTrue);
    expect(TicketState.canChange(_b(dep: now.add(const Duration(hours: 5)), cancelled: true)), isFalse);
    expect(TicketState.canChange(_b(dep: now.add(const Duration(hours: 5)), status: FlightStatus.cancelled)), isFalse); // 결항은 다른 버튼
    expect(TicketState.canChange(_b(dep: now.subtract(const Duration(hours: 5)))), isFalse);
  });

  test('삭제(숨기기)는 취소·지난 티켓만 (결항은 처리한 뒤)', () {
    expect(TicketState.canHide(_b(dep: now.add(const Duration(days: 1)))), isFalse);
    expect(TicketState.canHide(_b(dep: now.add(const Duration(days: 1)), cancelled: true)), isTrue);
    expect(TicketState.canHide(_b(dep: now.add(const Duration(days: 1)), status: FlightStatus.cancelled)), isFalse); // 결항: 변경·취소 먼저
    expect(TicketState.canHide(_b(dep: now.subtract(const Duration(days: 2)), status: FlightStatus.cancelled)), isFalse);
    expect(TicketState.canHide(_b(dep: now.add(const Duration(days: 1)), status: FlightStatus.cancelled, cancelled: true)), isTrue);
    expect(TicketState.canHide(_b(dep: now.subtract(const Duration(days: 2)), status: FlightStatus.closed)), isTrue);
    expect(TicketState.canHide(_b(dep: now, status: FlightStatus.active)), isFalse);
  });

  test('2시간 안 출발', () {
    expect(TicketState.departsSoon(_b(dep: now.add(const Duration(minutes: 80))), now), const Duration(minutes: 80));
    expect(TicketState.departsSoon(_b(dep: now.add(const Duration(hours: 3))), now), isNull);
    expect(TicketState.departsSoon(_b(dep: now.add(const Duration(minutes: 80)), status: FlightStatus.cancelled), now), isNull);
  });

  test('2시간 안 출발: 날짜를 넘겨도 (예: 11/19 23:50 → 11/20 00:30 = 40분)', () {
    final midnight = DateTime(now.year, now.month, now.day + 1); // 내일 0시 (지난 여행으로 보지 않게 앞날짜로)
    final at = midnight.subtract(const Duration(minutes: 10)); // 23:50
    expect(TicketState.departsSoon(_b(dep: midnight.add(const Duration(minutes: 30))), at), const Duration(minutes: 40));
    expect(TicketState.departsSoon(_b(dep: midnight.add(const Duration(minutes: 111))), at), isNull); // 2시간 1분 뒤
  });

  test('좌석 등급별 가격 (v4.9): 1~6열 비즈니스, 가격이 없으면 일반석의 3배', () {
    expect(cabinOf('12K'), CabinClass.business);
    expect(cabinOf('28A'), CabinClass.economy);
    final f = Flight(id: 'X-1', flightNo: 'KE901', flightDate: DateTime(2026, 11, 21), tailNo: 'HL8250', status: FlightStatus.scheduled, price: 280000);
    expect(f.priceFor('30A'), 280000);
    expect(f.priceFor('2A'), 840000);
    final g = Flight(id: 'X-1', flightNo: 'KE901', flightDate: DateTime(2026, 11, 21), tailNo: 'HL8250', status: FlightStatus.scheduled, price: 280000, businessPrice: 990000);
    expect(g.priceFor('1C'), 990000);
  });
}
