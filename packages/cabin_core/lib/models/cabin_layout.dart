/// 배치 현황 화면에 그리는 좌석 배치 (시연용 대형기 예시).
/// 실제 기종마다 다르므로, 필요하면 이 값만 바꾸면 된다.
class CabinSection {
  const CabinSection({
    required this.name,
    required this.firstRow,
    required this.lastRow,
    required this.blocks,
    this.skipRows = const {},
  });

  final String name;
  final int firstRow;
  final int lastRow;

  /// 통로로 나뉜 좌석 묶음. 예: [[A,B,C],[D,E,F,G],[H,J,K]] = 3-4-3
  final List<List<String>> blocks;

  /// 없는 열 번호 (항공사에 따라 13열 등을 건너뜀)
  final Set<int> skipRows;

  Iterable<int> get rows sync* {
    for (var r = firstRow; r <= lastRow; r++) {
      if (!skipRows.contains(r)) yield r;
    }
  }

  int get seatsPerRow => blocks.fold(0, (n, b) => n + b.length);
}

/// (시연 브랜치) KE901 B777-300ER — 일등석 1–2열·프레스티지 7–12열(1-2-1), 일반석 28–57열(3-3-3, 43열 없음).
/// DB public.valid_seat 와 같아야 한다 (test/seat_rule_test.dart). 화면 기준 UI_SPEC 7.2
const demoCabin = [
  CabinSection(name: '일등석', firstRow: 1, lastRow: 2, blocks: [
    ['A'],
    ['E', 'F'],
    ['K'],
  ]),
  CabinSection(name: '프레스티지', firstRow: 7, lastRow: 12, blocks: [
    ['A'],
    ['E', 'F'],
    ['K'],
  ]),
  CabinSection(name: '일반석', firstRow: 28, lastRow: 57, skipRows: {43}, blocks: [
    ['A', 'B', 'C'],
    ['D', 'E', 'F'],
    ['H', 'J', 'K'],
  ]),
];

/// 좌석이 속한 객실 (배치에 없는 열이면 null)
CabinSection? sectionOf(String seat) {
  final row = int.tryParse(RegExp(r'^\d+').stringMatch(seat) ?? '') ?? 0;
  for (final s in demoCabin) {
    if (row >= s.firstRow && row <= s.lastRow && !s.skipRows.contains(row)) return s;
  }
  return null;
}

/// 좌석 등급 (가격·탑승권 디자인, v4.9) — DB public.seat_cabin 과 같은 규칙: (시연 브랜치) 1–12열 비즈니스(일등석·프레스티지), 나머지 일반석
enum CabinClass { business, economy }

/// 비즈니스(일등석·프레스티지)의 마지막 열
const businessLastRow = 12;

CabinClass cabinOf(String seat) {
  final row = int.tryParse(RegExp(r'^\d+').stringMatch(seat) ?? '') ?? 99;
  return row <= businessLastRow ? CabinClass.business : CabinClass.economy;
}
