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

/// 비즈니스 1–6열(2-2-2), 일반석 10–48열(3-4-3, 13열 없음)
const demoCabin = [
  CabinSection(name: '비즈니스', firstRow: 1, lastRow: 6, blocks: [
    ['A', 'C'],
    ['D', 'F'],
    ['H', 'K'],
  ]),
  CabinSection(name: '일반석', firstRow: 10, lastRow: 48, skipRows: {13}, blocks: [
    ['A', 'B', 'C'],
    ['D', 'E', 'F', 'G'],
    ['H', 'J', 'K'],
  ]),
];

/// 좌석 등급 (가격·탑승권 디자인, v4.9) — DB public.seat_cabin 과 같은 규칙: 비즈니스 1–6열, 나머지 일반석
enum CabinClass { business, economy }

CabinClass cabinOf(String seat) {
  final row = int.tryParse(RegExp(r'^\d+').stringMatch(seat) ?? '') ?? 99;
  return row <= demoCabin.first.lastRow ? CabinClass.business : CabinClass.economy;
}
