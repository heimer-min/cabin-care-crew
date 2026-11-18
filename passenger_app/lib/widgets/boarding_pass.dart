import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/material.dart';

import '../l10n.dart';
import 'common.dart';

/// 탑승권 카드 (남색 그라디언트). 홀로 티켓(HoloTicket)도 이 카드를 그대로 쓰고 위에 빛 층만 얹는다.
/// 구성: 브랜드 줄 → 출발·도착 → (점선) → 편명·날짜 / 탑승객·좌석 → (점선) → 예약번호 줄
class BoardingPass extends StatelessWidget {
  const BoardingPass({super.key, required this.booking, this.shadow = true});
  final Booking booking;
  final bool shadow;

  static const _label = TextStyle(color: Color(0xFFB9CCDD), fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 1.0);

  @override
  Widget build(BuildContext context) {
    final b = booking, f = b.flight!;
    final st = TicketState.of(b);

    Widget field(String k, String v, {TextStyle? valueStyle, CrossAxisAlignment align = CrossAxisAlignment.start}) => Column(
          crossAxisAlignment: align,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(k.toUpperCase(), style: _label, maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: align == CrossAxisAlignment.end ? Alignment.centerRight : Alignment.centerLeft,
              child: Text(v, maxLines: 1, style: valueStyle ?? const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
            ),
          ],
        );

    return Container(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [AppColors.navyDark, AppColors.navyLight], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(24),
        boxShadow: shadow ? const [BoxShadow(color: Color(0x33102B48), blurRadius: 18, offset: Offset(0, 8))] : null,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                const TextSpan(text: 'CABIN CARE '),
                const TextSpan(text: '✦', style: TextStyle(color: AppColors.gold)),
                TextSpan(
                  text: '  ${L.t('boardingPass')}',
                  style: const TextStyle(color: Colors.white70, letterSpacing: 1.4, fontSize: 10),
                ),
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, letterSpacing: 2, fontSize: 12),
            ),
          ),
          const SizedBox(width: 8),
          StateBadge(st),
        ]),
        const SizedBox(height: 18),
        RouteLine(flight: f, onDark: true, size: 34),
        const SizedBox(height: 18),
        const _Perforation(),
        const SizedBox(height: 16),
        // 2열 × 2행 정렬: (편명 | 날짜) / (탑승객 | 좌석)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 11, child: field(L.t('flightNo'), f.flightNo)),
          const SizedBox(width: 12),
          Expanded(flex: 14, child: field(L.t('dateLabel'), L.date(f.flightDate))),
        ]),
        const SizedBox(height: 16),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 11, child: field(L.t('passenger'), b.passengerName)),
          const SizedBox(width: 12),
          Expanded(
            flex: 14,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 7, 14, 8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.gold.withValues(alpha: 0.7)),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(L.t('seat').toUpperCase(), style: _label.copyWith(color: AppColors.gold)),
                  const SizedBox(width: 10),
                  Text(b.seat, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900, height: 1.0)),
                ]),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 16),
        const _Perforation(),
        const SizedBox(height: 12),
        Row(children: [
          Text(L.t('pnr').toUpperCase(), style: _label),
          const Spacer(),
          Text(b.pnr, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: 3.0)),
        ]),
      ]),
    );
  }
}

/// 티켓 절취선 (점선)
class _Perforation extends StatelessWidget {
  const _Perforation();

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 1,
        width: double.infinity,
        child: CustomPaint(painter: _DashPainter()),
      );
}

class _DashPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: 0.28)
      ..strokeWidth = 1;
    const dash = 5.0, gap = 4.0;
    for (double x = 0; x < size.width; x += dash + gap) {
      canvas.drawLine(Offset(x, 0.5), Offset((x + dash).clamp(0, size.width), 0.5), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
