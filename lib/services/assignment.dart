import 'package:cabin_core/cabin_core.dart';

/// 운영 페이지에서 정한 내 배치 한 줄 (v4 2단계, 서버 함수 my_assignments)
class CrewAssignment {
  const CrewAssignment({
    required this.id,
    required this.flightUid,
    required this.flightNo,
    required this.flightDate,
    required this.tailNo,
    required this.status,
    required this.isPurser,
    this.origin,
    this.destination,
    this.depTime,
    this.arrTime,
    this.zoneFrom,
    this.zoneTo,
    this.purserName,
  });

  final String id;
  final String flightUid;
  final String flightNo;
  final DateTime flightDate;
  final String tailNo;
  final FlightStatus status;
  final bool isPurser;
  final String? origin;
  final String? destination;
  final DateTime? depTime;
  final DateTime? arrTime;
  final int? zoneFrom;
  final int? zoneTo;
  final String? purserName; // 이 편의 사무장 이름 (없으면 null)

  factory CrewAssignment.fromJson(Map<String, dynamic> j) => CrewAssignment(
        id: j['assignment_id'] as String,
        flightUid: j['flight_uid'] as String,
        flightNo: j['flight_no'] as String,
        flightDate: DateTime.parse(j['flight_date'] as String),
        tailNo: j['tail_no'] as String,
        status: FlightStatus.from(j['status'] as String?),
        isPurser: j['is_purser'] as bool? ?? false,
        origin: j['origin'] as String?,
        destination: j['destination'] as String?,
        depTime: _time(j['dep_time']),
        arrTime: _time(j['arr_time']),
        zoneFrom: (j['zone_from'] as num?)?.toInt(),
        zoneTo: (j['zone_to'] as num?)?.toInt(),
        purserName: j['purser_name'] as String?,
      );

  static DateTime? _time(Object? v) => v == null ? null : DateTime.parse(v as String).toLocal();

  /// '21–40열' / '전체 좌석'
  String get zoneLabel => zoneFrom == null || zoneTo == null ? '전체 좌석' : '$zoneFrom–$zoneTo열';

  /// 배치가 바뀌었는지 비교할 값 (운항편·기체·구역·사무장)
  String get signature => '$flightUid|$tailNo|$zoneFrom|$zoneTo|$isPurser|${status.value}';

  /// 앱을 열 때 연결할 배치: 운항 중 → 없으면 아직 끝나지 않은 가장 가까운 예정 → 없으면 null
  static CrewAssignment? pick(List<CrewAssignment> list, DateTime now) {
    final active = list.where((a) => a.status == FlightStatus.active).toList();
    if (active.isNotEmpty) return active.first;
    final upcoming = list
        .where((a) => a.status == FlightStatus.scheduled && (a.arrTime ?? a.flightDate.add(const Duration(days: 1))).isAfter(now))
        .toList()
      ..sort((a, b) => (a.depTime ?? a.flightDate).compareTo(b.depTime ?? b.flightDate));
    return upcoming.isEmpty ? null : upcoming.first;
  }
}
