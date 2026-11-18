import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/material.dart';

import '../l10n.dart';
import 'common.dart';

/// 탑승권 카드 (남색 그라디언트). 홀로 티켓(HoloTicket)도 이 카드를 그대로 쓰고 위에 빛 층만 얹는다.
class BoardingPass extends StatelessWidget {
  const BoardingPass({super.key, required this.booking, this.shadow = true});
  final Booking booking;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final b = booking, f = b.flight!;
    final st = TicketState.of(b);
    Widget cell(String k, String v) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(k, style: const TextStyle(color: Color(0xFFC9D8E6), fontSize: 11, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(v, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [AppColors.navyDark, AppColors.navyLight], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(22),
        boxShadow: shadow ? const [BoxShadow(color: Color(0x33102B48), blurRadius: 18, offset: Offset(0, 8))] : null,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text.rich(TextSpan(children: [
            TextSpan(text: 'CABIN CARE '),
            TextSpan(text: '✦', style: TextStyle(color: AppColors.gold)),
          ]), style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, letterSpacing: 2, fontSize: 12)),
          const SizedBox(width: 8),
          Text(L.t('boardingPass'), style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w800, letterSpacing: 1.4, fontSize: 10)),
          const Spacer(),
          StateBadge(st),
        ]),
        const SizedBox(height: 18),
        RouteLine(flight: f, onDark: true, size: 34),
        const SizedBox(height: 18),
        const Divider(color: Colors.white24, height: 1),
        const SizedBox(height: 14),
        Row(children: [cell(L.t('flightNo'), f.flightNo), cell(L.t('dateLabel'), L.date(f.flightDate)), cell(L.t('seat'), b.seat)]),
        const SizedBox(height: 12),
        Row(children: [cell(L.t('passenger'), b.passengerName), cell(L.t('pnr'), b.pnr)]),
      ]),
    );
  }
}
