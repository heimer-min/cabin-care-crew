import 'package:cabin_core/cabin_core.dart';
import 'package:flutter_test/flutter_test.dart';

/// (시연 브랜치) 공항 현지 시각 — KE901 ICN 12:05 → CDG 18:35 (UI_SPEC 7.5)
void main() {
  String hm(DateTime? t) => '${t!.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  test('KE901: 출발은 서울, 도착은 파리 시각', () {
    final dep = DateTime.parse('2026-11-27T03:05:00Z'), arr = DateTime.parse('2026-11-27T17:35:00Z');
    expect(hm(airportClock(dep, 'ICN')), '12:05');
    expect(hm(airportClock(arr, 'CDG')), '18:35');
    expect(airportClock(arr, 'CDG')!.day, 27);
  });

  test('파리 서머타임(+2)과 겨울(+1)', () {
    expect(hm(airportClock(DateTime.parse('2026-07-01T10:00:00Z'), 'CDG')), '12:00');
    expect(hm(airportClock(DateTime.parse('2026-10-25T00:30:00Z'), 'CDG')), '02:30'); // 바뀌기 직전
    expect(hm(airportClock(DateTime.parse('2026-10-25T01:30:00Z'), 'CDG')), '02:30'); // 바뀐 뒤
  });

  test('도시 이름', () {
    expect(airportCity('CDG'), '파리/샤를 드골');
    expect(airportCity('CDG', lang: 'fr'), 'Paris-Charles de Gaulle');
  });
}
