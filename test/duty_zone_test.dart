import 'package:cabin_care_crew/services/duty_zone.dart';
import 'package:cabin_core/cabin_core.dart';
import 'package:flutter_test/flutter_test.dart';

/// 시연 구성의 듀티 구역 (UI_SPEC 7.3) — 모든 좌석은 정확히 한 승무원이 맡는다
void main() {
  const zones = [
    DutyZone(from: 1, to: 2, duty: 'PURSER'),
    DutyZone(from: 7, to: 15, duty: 'AP'),
    DutyZone(from: 28, to: 40, seats: 'ABCD', duty: 'YAL'),
    DutyZone(from: 28, to: 40, seats: 'EFGHJ', duty: 'YAR'),
    DutyZone(from: 41, to: 53, seats: 'ABCD', duty: 'YBL'),
    DutyZone(from: 41, to: 53, seats: 'EFGHJ', duty: 'YBR'),
  ];

  test('좌석 배치의 모든 좌석은 듀티 하나에만 속한다', () {
    for (final sec in demoCabin) {
      for (final seat in sec.seats) {
        final owners = zones.where((z) => z.owns(seat)).map((z) => z.duty).toList();
        expect(owners, hasLength(1), reason: '$seat → $owners');
      }
    }
  });

  test('시연 QR 6개 좌석의 담당', () {
    const qr = {'1A': 'PURSER', '8J': 'AP', '30C': 'YAL', '35H': 'YAR', '46B': 'YBL', '52J': 'YBR'};
    qr.forEach((seat, duty) => expect(zones.firstWhere((z) => z.owns(seat)).duty, duty));
  });

  test('겹침은 열과 좌석 문자가 모두 겹칠 때만', () {
    expect(zones[2].overlaps(zones[3]), isFalse);
    expect(zones[2].overlaps(const DutyZone(from: 40, to: 45, seats: 'D')), isTrue);
    expect(zones[2].overlaps(zones[4]), isFalse);
    expect(zones[0].overlaps(const DutyZone(from: 2, to: 8)), isTrue);
  });

  test('표시 글자', () {
    expect(zones[0].label, 'PURSER · 1–2열');
    expect(zones[3].label, 'YAR · 28–40열 E–J');
    expect(DutyZone.none.label, '전체 좌석');
    expect(DutyZone.none.coversSeat('30C'), isTrue);
    expect(DutyZone.none.owns('30C'), isFalse);
  });
}
