import 'package:cabin_care_passenger/screens/seat_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // 갤럭시에서 K열이 화면 밖으로 밀려나던 문제(오른쪽 여백을 계산에서 빠뜨림)가 다시 생기지 않게
  test('작은 폰부터 태블릿까지 좌석 한 줄이 화면 폭을 넘지 않는다', () {
    for (var w = 240.0; w <= 800; w += 4) {
      expect(SeatGeometry.rowWidth(w), lessThanOrEqualTo(w + 0.01), reason: '폭 $w');
    }
  });

  test('보통 폰(360·384·412)에서는 좌석이 누르기 충분히 큼', () {
    for (final w in [336.0, 360.0, 388.0]) {
      expect(SeatGeometry.seatSize(w), greaterThanOrEqualTo(22));
    }
  });
}
