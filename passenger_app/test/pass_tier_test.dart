import 'package:cabin_care_passenger/widgets/boarding_pass.dart';
import 'package:flutter_test/flutter_test.dart';

/// (시연 브랜치) 좌석 등급별 탑승권 (UI_SPEC 7.5-1)
void main() {
  test('1–2열 일등석, 7–12열 프레스티지, 28열부터 일반석', () {
    expect(passTierOf('1A'), PassTier.first);
    expect(passTierOf('2K'), PassTier.first);
    expect(passTierOf('8J'), PassTier.prestige);
    expect(passTierOf('12F'), PassTier.prestige);
    expect(passTierOf('30C'), PassTier.economy);
    expect(PassLook.of(PassTier.first).className, 'FIRST CLASS');
    expect(PassLook.of(PassTier.prestige).className, 'PRESTIGE CLASS');
    expect(PassLook.of(PassTier.economy).className, isNull);
  });
}
