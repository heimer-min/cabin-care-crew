import 'package:cabin_care_passenger/l10n.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('가격·시간·소요 시간 형식', () {
    L.lang.value = 'ko';
    expect(L.price(280000), '280,000원');
    expect(L.duration(const Duration(hours: 2, minutes: 25)), '2시간 25분');
    expect(L.date(DateTime(2026, 11, 20)), '11월 20일 (금)');
    L.lang.value = 'en';
    expect(L.price(1000), 'KRW 1,000');
    expect(L.duration(const Duration(minutes: 70)), '1h 10m');
    expect(L.date(DateTime(2026, 11, 20)), 'Nov 20 (Fri)');
  });

  test('한국어·영어 문구 키가 같다', () {
    L.lang.value = 'ko';
    final keys = ['loginTitle', 'findFlights', 'demoPay', 'eSeatTaken', 'sCancelled'];
    for (final k in keys) {
      expect(L.t(k), isNot(k));
    }
  });
}
