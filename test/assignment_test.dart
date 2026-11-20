import 'package:cabin_care_crew/services/assignment.dart';
import 'package:cabin_core/cabin_core.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> row(String no, String status, DateTime dep, {bool purser = false, int? from, int? to}) => {
      'assignment_id': 'a-$no',
      'flight_uid': '$no-20261119',
      'flight_no': no,
      'flight_date': '2026-11-19',
      'tail_no': 'HL8250',
      'status': status,
      'origin': 'ICN',
      'destination': 'NRT',
      'dep_time': dep.toUtc().toIso8601String(),
      'arr_time': dep.add(const Duration(hours: 2)).toUtc().toIso8601String(),
      'is_purser': purser,
      'zone_from': from,
      'zone_to': to,
      'purser_name': purser ? '김하늘' : null,
      'purser_crew_id': purser ? 'crew01' : null,
    };

void main() {
  final now = DateTime(2026, 11, 19, 8);

  test('서버 배치 한 줄을 읽는다 (구역·사무장)', () {
    final a = CrewAssignment.fromJson(row('KE901', 'scheduled', DateTime(2026, 11, 19, 9), purser: true, from: 1, to: 20));
    expect(a.isPurser, isTrue);
    expect(a.zoneLabel, '1–20열');
    expect(a.status, FlightStatus.scheduled);
    expect(CrewAssignment.fromJson(row('KE902', 'scheduled', DateTime(2026, 11, 19, 13))).zoneLabel, '전체 좌석');
  });

  test('앱을 열면 운항 중인 배치, 없으면 가장 가까운 다음 배치에 연결한다', () {
    final done = CrewAssignment.fromJson(row('KE1201', 'closed', DateTime(2026, 11, 19, 5)));
    final later = CrewAssignment.fromJson(row('KE902', 'scheduled', DateTime(2026, 11, 19, 13)));
    final next = CrewAssignment.fromJson(row('KE901', 'scheduled', DateTime(2026, 11, 19, 9)));
    final cancelled = CrewAssignment.fromJson(row('KE723', 'cancelled', DateTime(2026, 11, 19, 8, 30)));
    expect(CrewAssignment.pick([done, later, next, cancelled], now)?.flightNo, 'KE901');
    final active = CrewAssignment.fromJson(row('KE724', 'active', DateTime(2026, 11, 19, 7)));
    expect(CrewAssignment.pick([later, next, active], now)?.flightNo, 'KE724');
    expect(CrewAssignment.pick([done, cancelled], now), isNull);
  });

  test('구역·사무장이 바뀌면 비교 값이 달라진다 (배치 변경 알림)', () {
    final a = CrewAssignment.fromJson(row('KE901', 'scheduled', DateTime(2026, 11, 19, 9), from: 1, to: 20));
    final b = CrewAssignment.fromJson(row('KE901', 'scheduled', DateTime(2026, 11, 19, 9), from: 21, to: 40));
    expect(a.signature == b.signature, isFalse);
  });

  test('(시연) 도착 시각이 지난 날에도 예정 편에 연결하고, 듀티·좌석 문자를 읽는다', () {
    final j = row('KE901', 'scheduled', DateTime(2026, 11, 27, 12, 5), from: 28, to: 42)
      ..['duty_code'] = 'YAL'
      ..['zone_seats'] = 'ABCD';
    final a = CrewAssignment.fromJson(j);
    expect(a.zoneLabel, 'YAL · 28–42열 A–D');
    expect(CrewAssignment.pick([a], DateTime(2026, 12, 3))?.flightNo, 'KE901');
  });
}
