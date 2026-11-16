/// 운항편 — 편명 + 출발일 (id 예: KE901-20261112), 투입된 기체, 상태
/// Supabase `public.flights` 한 행. 승무원 앱의 '비행 시작'으로 만들어지고,
/// 승객 요청은 서버가 '그 기체에서 운항 중인 운항편'을 찾아 붙인다.
class Flight {
  const Flight({
    required this.id,
    required this.flightNo,
    required this.flightDate,
    required this.tailNo,
    required this.active,
  });

  final String id;
  final String flightNo;
  final DateTime flightDate;
  final String tailNo;
  final bool active;

  factory Flight.fromJson(Map<String, dynamic> j) => Flight(
        id: j['id'] as String,
        flightNo: j['flight_no'] as String,
        flightDate: DateTime.parse(j['flight_date'] as String),
        tailNo: j['tail_no'] as String,
        active: j['status'] == 'active',
      );

  /// 편명 + 출발일로 운항편 id 만들기 (DB와 같은 규칙)
  static String idOf(String flightNo, DateTime date) =>
      '$flightNo-${date.year}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}';
}
