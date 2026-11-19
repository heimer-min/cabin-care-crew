import 'flight.dart';

/// 예약(티켓) — Supabase `public.bookings` 한 행 (본인 것만 조회 가능)
class Booking {
  const Booking({
    required this.id,
    required this.pnr,
    required this.flightUid,
    required this.seat,
    required this.passengerName,
    required this.price,
    required this.cancelled,
    required this.createdAt,
    this.flight,
    this.rebookedFrom,
    this.rebookKind,
  });

  final String id;
  final String pnr; // 예약번호 6자리
  final String flightUid;
  final String seat;
  final String passengerName;
  final int price;
  final bool cancelled;
  final DateTime createdAt;

  /// 결항으로 옮겨 오기 전 운항편 id (예: KE901-20261119, v4 3단계)
  final String? rebookedFrom;

  /// 옮긴 이유: 'cancel' 결항으로 변경, 'change' 승객이 스스로 변경 (v4.7, 예전 행은 null = 결항)
  final String? rebookKind;

  /// 함께 불러온 운항편 (select '*, flight:flights(*)')
  final Flight? flight;

  factory Booking.fromJson(Map<String, dynamic> j) => Booking(
        id: j['id'] as String,
        pnr: j['pnr'] as String,
        flightUid: j['flight_uid'] as String,
        seat: j['seat'] as String,
        passengerName: j['passenger_name'] as String,
        price: (j['price'] as num?)?.toInt() ?? 0,
        cancelled: j['status'] == 'cancelled',
        createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
        rebookedFrom: j['rebooked_from'] as String?,
        rebookKind: j['rebook_kind'] as String?,
        flight: j['flight'] is Map ? Flight.fromJson(Map<String, dynamic>.from(j['flight'] as Map)) : null,
      );
}
