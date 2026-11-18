import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/material.dart';

import '../l10n.dart';

/// 남색 그라디언트 헤더 (승객 웹·승무원 앱과 같은 모양, 아래만 둥근 모서리)
class HeroHeader extends StatelessWidget {
  const HeroHeader({super.key, required this.title, this.subtitle, this.trailing, this.leading, this.bottom});

  final String title;
  final String? subtitle;
  final Widget? trailing; // 브랜드 줄 오른쪽 (언어 버튼·메뉴)
  final Widget? leading; // 브랜드 줄 왼쪽 (뒤로 가기)
  final Widget? bottom;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [AppColors.navyDark, AppColors.navyLight], begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
        ),
        padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 12, 16, 22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (leading != null) ...[leading!, const SizedBox(width: 4)],
            const Text.rich(TextSpan(children: [
              TextSpan(text: 'CABIN CARE '),
              TextSpan(text: '✦', style: TextStyle(color: AppColors.gold)),
            ]), style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, letterSpacing: 2, fontSize: 13)),
            const SizedBox(width: 10),
            Text(L.t('brandSub'), style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w800, letterSpacing: 1.6, fontSize: 10)),
            const Spacer(),
            ?trailing,
          ]),
          const SizedBox(height: 14),
          Text(title, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.6, height: 1.3)),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(subtitle!, style: const TextStyle(color: Color(0xFFE0EBF4), fontSize: 13, height: 1.6)),
          ],
          if (bottom != null) ...[const SizedBox(height: 14), bottom!],
        ]),
      );
}

/// 언어 버튼: 🌐 + (LANGUAGE / 지금 언어) + ▾ — 승객 웹과 같은 모양
class LangButton extends StatelessWidget {
  const LangButton({super.key});

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
        tooltip: 'Language / 언어',
        onSelected: L.set,
        itemBuilder: (_) => [
          for (final l in L.langs)
            PopupMenuItem(value: l.$1, child: Text(l.$1 == 'en' ? l.$2 : '${l.$2} — Korean')),
        ],
        child: Container(
          padding: const EdgeInsets.fromLTRB(9, 5, 10, 5),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.4)),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Text('🌐', style: TextStyle(fontSize: 16)),
            const SizedBox(width: 6),
            Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              const Text('LANGUAGE', style: TextStyle(color: Color(0xFFC9D8E6), fontSize: 8.5, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
              Text(L.langName(L.lang.value), style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(width: 6),
            const Text('▾', style: TextStyle(color: Colors.white70, fontSize: 11)),
          ]),
        ),
      );
}

/// 티켓 상태: 예정 · 운항 중 · 지난 여행 · 취소됨 (UI_SPEC 4.6.3)
enum TicketState {
  scheduled('sScheduled', Color(0xFF215A8C), Color(0xFFE3EFFA)),
  active('sActive', Color(0xFF21653F), Color(0xFFE4F4EA)),
  closed('sClosed', Color(0xFF5B6C7E), Color(0xFFEEF1F5)),
  cancelled('sCancelled', Color(0xFF5B6C7E), Color(0xFFEEF1F5));

  const TicketState(this.key, this.color, this.background);
  final String key;
  final Color color;
  final Color background;

  static TicketState of(Booking b) {
    if (b.cancelled) return cancelled;
    final f = b.flight;
    if (f == null) return closed;
    return switch (f.status) {
      FlightStatus.active => active,
      FlightStatus.closed => closed,
      FlightStatus.scheduled => _past(f) ? closed : scheduled,
    };
  }

  /// 예정인데 도착 시각(없으면 출발일)이 지났으면 지난 여행으로 본다
  static bool _past(Flight f) {
    final end = f.arrTime ?? f.flightDate.add(const Duration(days: 1));
    return end.isBefore(DateTime.now());
  }

  bool get upcoming => this == scheduled || this == active;
}

class StateBadge extends StatelessWidget {
  const StateBadge(this.state, {super.key});
  final TicketState state;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: state.background, borderRadius: BorderRadius.circular(20)),
        child: Text(L.t(state.key), style: TextStyle(color: state.color, fontSize: 12, fontWeight: FontWeight.w800)),
      );
}

/// ICN ──✈── NRT (코드 크게, 아래 도시·시각)
class RouteLine extends StatelessWidget {
  const RouteLine({super.key, required this.flight, this.onDark = false, this.size = 28});
  final Flight flight;
  final bool onDark;
  final double size;

  @override
  Widget build(BuildContext context) {
    final main = onDark ? Colors.white : AppColors.navy;
    final sub = onDark ? const Color(0xFFC9D8E6) : Colors.black54;
    Widget end(String? code, DateTime? t, CrossAxisAlignment a) => Column(crossAxisAlignment: a, children: [
          Text(code ?? '---', style: TextStyle(fontSize: size, fontWeight: FontWeight.w900, color: main, letterSpacing: 0.5)),
          Text(airportCity(code, english: L.en), style: TextStyle(fontSize: 12, color: sub)),
          const SizedBox(height: 2),
          Text(L.time(t), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: main)),
        ]);
    final dur = flight.depTime != null && flight.arrTime != null ? L.duration(flight.arrTime!.difference(flight.depTime!)) : '';
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      end(flight.origin, flight.depTime, CrossAxisAlignment.start),
      Expanded(
        child: Padding(
          padding: EdgeInsets.only(top: size * 0.45, left: 10, right: 10),
          child: Column(children: [
            Row(children: [
              Expanded(child: Divider(color: sub, thickness: 1)),
              Icon(Icons.flight_rounded, size: 18, color: onDark ? AppColors.gold : AppColors.blue),
              Expanded(child: Divider(color: sub, thickness: 1)),
            ]),
            Text(dur, style: TextStyle(fontSize: 11, color: sub)),
          ]),
        ),
      ),
      end(flight.destination, flight.arrTime, CrossAxisAlignment.end),
    ]);
  }
}

/// 티켓 카드 (내 티켓 목록)
class TicketCard extends StatelessWidget {
  const TicketCard({super.key, required this.booking, required this.onTap});
  final Booking booking;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final b = booking, f = b.flight, st = TicketState.of(b);
    return Opacity(
      opacity: st.upcoming ? 1 : 0.6,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.line)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text('${f?.flightNo ?? b.flightUid} · ${f == null ? '' : L.date(f.flightDate)}',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.black54)),
                ),
                StateBadge(st),
              ]),
              const SizedBox(height: 10),
              if (f != null) RouteLine(flight: f),
              const SizedBox(height: 10),
              Text('${L.t('seat')} ${b.seat} · ${L.t('pnr')} ${b.pnr}',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.navy)),
            ]),
          ),
        ),
      ),
    );
  }
}

void toast(BuildContext context, String msg) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));

/// 상태 표시줄(시계·배터리) 자리를 남색으로 덮는다. 화면을 내려도 내용이 그 아래로 비치지 않게
/// (Scaffold.appBar에 넣으면 body의 위 여백이 자동으로 빠져 HeroHeader가 바로 아래에서 시작)
PreferredSizeWidget statusBarCover() => AppBar(
      toolbarHeight: 0,
      backgroundColor: AppColors.navyDark,
      elevation: 0,
      scrolledUnderElevation: 0,
      automaticallyImplyLeading: false,
    );
