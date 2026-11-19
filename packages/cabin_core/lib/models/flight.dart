import 'cabin_layout.dart';

/// 운항편 상태: 예정(티켓 판매 중) → 운항 중(승무원이 비행 시작) → 종료, 또는 결항(운영 페이지, v4)
enum FlightStatus {
  scheduled('scheduled', '예정'),
  active('active', '운항 중'),
  closed('closed', '종료'),
  cancelled('cancelled', '결항');

  const FlightStatus(this.value, this.label);
  final String value;
  final String label;

  static FlightStatus from(String? v) =>
      FlightStatus.values.firstWhere((s) => s.value == v, orElse: () => FlightStatus.closed);
}

/// 운항편 — 편명 + 출발일 (id 예: KE901-20261112), 투입된 기체, 상태, 스케줄
/// Supabase `public.flights` 한 행. 운항 스케줄로 미리 등록(예정)되거나,
/// 승무원 앱의 '비행 시작'으로 만들어진다. 승객 요청은 서버가 '그 기체에서 운항 중인 운항편'을 붙인다.
class Flight {
  const Flight({
    required this.id,
    required this.flightNo,
    required this.flightDate,
    required this.tailNo,
    required this.status,
    this.origin,
    this.destination,
    this.depTime,
    this.arrTime,
    this.price,
    this.startedAt,
    this.schedDepTime,
    this.businessPrice,
  });

  final String id;
  final String flightNo;
  final DateTime flightDate;
  final String tailNo;
  final FlightStatus status;

  /// 스케줄 정보 (승무원이 바로 시작한 운항편은 비어 있음)
  final String? origin; // 공항 코드 (예: ICN)
  final String? destination;
  final DateTime? depTime;
  final DateTime? arrTime;
  final int? price; // 시연용 가격(원) — 일반석
  final int? businessPrice; // 비즈니스석 (v4.9, 없으면 일반석의 3배 — 서버 book_ticket과 같음)

  /// 이 좌석을 살 때 가격
  int priceFor(String seat) => cabinOf(seat) == CabinClass.business ? (businessPrice ?? (price ?? 0) * 3) : (price ?? 0);
  final DateTime? startedAt;

  /// 처음 정한 출발 시각 — 운영 페이지에서 출발을 늦추면 그대로 남고 depTime만 바뀐다 (v4.7)
  final DateTime? schedDepTime;

  /// 지연: 예정 편이 처음 정한 출발보다 늦게 뜨면 그 시간, 아니면 0
  Duration get delay {
    final s = schedDepTime, d = depTime;
    if (status != FlightStatus.scheduled || s == null || d == null || !d.isAfter(s)) return Duration.zero;
    return d.difference(s);
  }

  bool get delayed => delay.inMinutes > 0;

  bool get active => status == FlightStatus.active;
  bool get scheduled => status == FlightStatus.scheduled;

  bool get cancelled => status == FlightStatus.cancelled;

  /// 티켓을 살 수 있는지 (예정·운항 중)
  bool get bookable => status == FlightStatus.scheduled || status == FlightStatus.active;

  factory Flight.fromJson(Map<String, dynamic> j) => Flight(
        id: j['id'] as String,
        flightNo: j['flight_no'] as String,
        flightDate: DateTime.parse(j['flight_date'] as String),
        tailNo: j['tail_no'] as String,
        status: FlightStatus.from(j['status'] as String?),
        origin: j['origin'] as String?,
        destination: j['destination'] as String?,
        depTime: _time(j['dep_time']),
        arrTime: _time(j['arr_time']),
        price: (j['price'] as num?)?.toInt(),
        startedAt: _time(j['started_at']),
        schedDepTime: _time(j['sched_dep_time']),
        businessPrice: (j['business_price'] as num?)?.toInt(),
      );

  static DateTime? _time(Object? v) => v == null ? null : DateTime.parse(v as String).toLocal();

  /// 편명 + 출발일로 운항편 id 만들기 (DB와 같은 규칙)
  static String idOf(String flightNo, DateTime date) =>
      '$flightNo-${date.year}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}';
}
