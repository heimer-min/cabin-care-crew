import 'package:flutter/material.dart';

enum RequestStatus {
  // 색은 docs/UI_SPEC.md 1.2 상태 색과 동일 (웹 .s-pending 등)
  pending('pending', '접수됨', Color(0xFF8A6116), Color(0xFFFFF4DC)),
  inProgress('in_progress', '준비 중', Color(0xFF215A8C), Color(0xFFE3EFFA)),
  done('done', '완료', Color(0xFF21653F), Color(0xFFE4F4EA));

  const RequestStatus(this.value, this.label, this.color, this.background);
  final String value;
  final String label;
  final Color color;
  final Color background;

  static RequestStatus from(String? v) =>
      RequestStatus.values.firstWhere((s) => s.value == v, orElse: () => RequestStatus.pending);
}

/// 요청에 담긴 품목 한 줄 (requests.items 의 원소)
class RequestLine {
  const RequestLine({required this.category, required this.categoryLabel, required this.item, required this.quantity, this.meal});

  final String category;
  final String categoryLabel;
  final String item;
  final int quantity;
  final String? meal;

  factory RequestLine.fromJson(Map<String, dynamic> j) => RequestLine(
        category: j['category'] as String? ?? 'other',
        categoryLabel: j['category_label'] as String? ?? '',
        item: j['item'] as String? ?? '',
        quantity: (j['quantity'] as num?)?.toInt() ?? 1,
        meal: j['meal'] as String?,
      );

  String get emoji => emojiFor(category);

  /// ☕ 음료 및 다과 · 커피 ×2
  String get text => '$emoji $categoryLabel · $item${quantity > 1 ? ' ×$quantity' : ''}';
}

String emojiFor(String category) => switch (category) {
      'drink' => '☕',
      'comfort' => '🛏️',
      'meal' => '🍽️',
      'duty' => '🛍️',
      'mixed' => '📋',
      _ => '💬',
    };

/// Supabase `public.requests` 한 행
class CabinRequest {
  CabinRequest({
    required this.id,
    required this.createdAt,
    required this.updatedAt,
    required this.flight,
    required this.seat,
    required this.category,
    required this.categoryLabel,
    required this.item,
    required this.quantity,
    required this.status,
    this.flightUid,
    this.tailNo,
    this.meal,
    this.note,
    this.handledBy,
    this.bookingId,
    this.passengerName,
    List<RequestLine>? lines,
  }) : lines = (lines != null && lines.isNotEmpty)
            ? lines
            : [RequestLine(category: category, categoryLabel: categoryLabel, item: item, quantity: quantity, meal: meal)];

  final String id;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String flight;
  final String? flightUid; // 운항편 (예: KE901-20261112). 예전 방식 요청은 null
  final String? tailNo; // 기체 번호 (예: HL8250)
  final String seat;
  final String category;
  final String categoryLabel;
  final String item;
  final String? meal;
  final int quantity;
  final String? note;
  final RequestStatus status;
  final String? handledBy;

  /// 고객 앱 티켓으로 보낸 요청이면 예약 번호와 탑승객 이름 (QR 요청은 null)
  final String? bookingId;
  final String? passengerName;
  bool get viaTicket => bookingId != null || (passengerName?.isNotEmpty ?? false);

  /// 담긴 품목. items가 없는 예전 요청은 요약 칸으로 만든 한 줄
  final List<RequestLine> lines;

  /// 여러 가지를 한 번에 요청했는지
  bool get isMulti => lines.length > 1;

  factory CabinRequest.fromJson(Map<String, dynamic> j) => CabinRequest(
        id: j['id'] as String,
        createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
        updatedAt: DateTime.parse((j['updated_at'] ?? j['created_at']) as String).toLocal(),
        flight: j['flight'] as String,
        flightUid: j['flight_uid'] as String?,
        tailNo: j['tail_no'] as String?,
        seat: j['seat'] as String,
        category: j['category'] as String,
        categoryLabel: j['category_label'] as String,
        item: j['item'] as String,
        meal: j['meal'] as String?,
        quantity: (j['quantity'] as num?)?.toInt() ?? 1,
        note: j['note'] as String?,
        status: RequestStatus.from(j['status'] as String?),
        handledBy: j['handled_by'] as String?,
        bookingId: j['booking_id'] as String?,
        passengerName: j['passenger_name'] as String?,
        lines: (j['items'] as List?)?.whereType<Map>().map((e) => RequestLine.fromJson(Map<String, dynamic>.from(e))).toList(),
      );

  String get emoji => isMulti ? '📋' : emojiFor(category);

  /// 좌석의 열 번호 (24A → 24)
  int get row => int.tryParse(seat.substring(0, seat.length - 1)) ?? 0;

  /// 한 가지: '편의용품 · 담요 ×2' / 여러 가지: '요청 3가지'
  String get title => isMulti ? '요청 ${lines.length}가지' : '$categoryLabel · $item${quantity > 1 ? ' ×$quantity' : ''}';

  /// 알림 본문용 한 줄: '커피 ×2 · 담요 · 휴지'
  String get itemsText => lines.map((l) => '${l.item}${l.quantity > 1 ? ' ×${l.quantity}' : ''}').join(' · ');

  /// 접수 후 10분이 지났는데 아직 끝나지 않은 요청
  bool isLate(DateTime now) => status != RequestStatus.done && now.difference(createdAt).inMinutes >= 10;
}
