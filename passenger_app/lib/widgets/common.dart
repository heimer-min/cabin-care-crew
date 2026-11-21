import 'dart:math' as math;

import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n.dart';

/// 남색 그라디언트 헤더 (승객 웹·승무원 앱과 같은 모양, 아래만 둥근 모서리)
class HeroHeader extends StatelessWidget {
  const HeroHeader({super.key, required this.title, this.subtitle, this.trailing, this.leading, this.bottom, this.figure});

  final String title;
  final String? subtitle;
  final Widget? trailing; // 브랜드 줄 오른쪽 (언어 버튼·메뉴)
  final Widget? leading; // 브랜드 줄 왼쪽 (뒤로 가기)
  final Widget? bottom;

  /// (시연 브랜치) 제목 왼쪽에 서 있는 캐릭터 그림 — 머리 띠 안에 들어감 (UI_SPEC 7.5)
  final Widget? figure;
  static const _figureH = 124.0, _figureGap = 104.0;

  @override
  Widget build(BuildContext context) {
    final box = Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: AppPalette.hero,
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
        ),
        padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 12, 16, 22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (leading != null) ...[leading!, const SizedBox(width: 4)],
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  const TextSpan(text: 'CABIN CARE '),
                  const TextSpan(text: '✦', style: TextStyle(color: AppPalette.accent)),
                  TextSpan(
                    text: '  ${L.t('brandSub')}',
                    style: const TextStyle(color: AppPalette.onHeroSub, letterSpacing: 1.6, fontSize: 10),
                  ),
                ]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppPalette.onHero, fontWeight: FontWeight.w800, letterSpacing: 2, fontSize: 13),
              ),
            ),
            if (trailing != null) const SizedBox(width: 8),
            ?trailing,
          ]),
          SizedBox(height: figure == null ? 14 : 4),
          Container(
            // 캐릭터가 있으면 제목은 그 오른쪽, 캐릭터 키에 맞춰 아래쪽 정렬
            constraints: BoxConstraints(minHeight: figure == null ? 0 : _figureH - 22),
            padding: EdgeInsets.only(left: figure == null ? 0 : _figureGap),
            alignment: Alignment.bottomLeft,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(title, style: const TextStyle(color: AppPalette.onHero, fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.6, height: 1.3)),
              if (subtitle != null) ...[
                const SizedBox(height: 6),
                Text(subtitle!, style: const TextStyle(color: AppPalette.onHeroSub, fontSize: 13, height: 1.6)),
              ],
            ]),
          ),
          if (bottom != null) ...[const SizedBox(height: 14), bottom!],
        ]),
      );
    if (figure == null) return box;
    // 캐릭터는 머리 띠 안에서 아래 끝에 서고, 둥근 모서리 밖으로 나가지 않게 같이 잘라 낸다
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(26)),
      child: Stack(children: [box, Positioned(left: 14, bottom: 0, height: _figureH, child: figure!)]),
    );
  }
}

/// (시연 브랜치) AI 도우미 캐릭터 — 토끼 승무원 (UI_SPEC 7.5)
class AiCharacter {
  static const bust = 'assets/character/bust.png'; // 귀~상반신 (배경 없음)
  static const face = 'assets/character/face.png'; // 얼굴

  /// 머리 띠 제목 왼쪽에 서는 상반신 (그림자 살짝)
  static Widget header() => DecoratedBox(
        decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x14102B48), blurRadius: 10, offset: Offset(0, 4))], shape: BoxShape.circle),
        child: Image.asset(bust, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
      );

  /// 말풍선 옆 작은 얼굴 동그라미
  static Widget avatar({double size = 34}) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(colors: [AppPalette.heroB, Color(0xFFFFFFDD)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: const [BoxShadow(color: Color(0x2E0B2540), blurRadius: 4, offset: Offset(0, 1))],
        ),
        child: ClipOval(child: Image.asset(face, fit: BoxFit.cover, filterQuality: FilterQuality.medium)),
      );
}

/// 언어 버튼: 🌐 + (LANGUAGE / 지금 언어) + ▾ — 누르면 이 알약 모양이 제자리에서 다이내믹 아일랜드처럼
/// 부드럽게(살짝 튕기듯) 커지면서 7개 언어 목록이 안에서 나타남
class LangButton extends StatefulWidget {
  const LangButton({super.key});

  @override
  State<LangButton> createState() => _LangButtonState();
}

const _kIslandBg = AppPalette.menuBg; // 펼친 메뉴 (색은 cabin_core AppPalette)
const _kPillBg = AppPalette.pillBg; // 닫힌 알약 (밝은 머리 띠 위)
const _kPillLine = AppPalette.pillLine;
const _kOptionHeight = 52.0;

class _LangButtonState extends State<LangButton> {
  bool _opened = false;

  Widget _header(String lang, {required bool open}) {
    final label = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text('LANGUAGE', maxLines: 1, style: TextStyle(color: AppPalette.pillSub, fontSize: 8.5, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
      Text(L.langName(lang), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: AppPalette.pillText, fontSize: 12.5, fontWeight: FontWeight.w800)),
    ]);
    return Row(mainAxisSize: open ? MainAxisSize.max : MainAxisSize.min, children: [
        const Text('🌐', style: TextStyle(fontSize: 16)),
        const SizedBox(width: 6),
        // 닫힌 알약은 글자 폭에 딱 맞게(Spacer가 있으면 IntrinsicWidth가 폭을 두 배로 잡음), 펼친 메뉴에서만 화살표를 오른쪽 끝으로
        // (시연 브랜치) 웹(CanvasKit)은 자간 넣은 'LANGUAGE' 폭을 짧게 재서 'LANGUA'로 잘림 → 웹에서만 최소 폭
        if (open) Expanded(child: label) else Flexible(child: kIsWeb ? ConstrainedBox(constraints: const BoxConstraints(minWidth: 74), child: label) : label),
        const SizedBox(width: 6),
        Icon(open ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded, size: 16, color: AppPalette.pillSub),
      ]);
  }

  Future<void> _open(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || _opened) return;
    HapticFeedback.selectionClick();
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final screen = MediaQuery.sizeOf(context);
    final menuWidth = math.min(236.0, screen.width - 24);
    final naturalBody = L.langs.length * _kOptionHeight + 14;
    final maxBody = math.max(160.0, screen.height * 0.72 - rect.height);
    final bodyHeight = math.min(naturalBody, maxBody);
    final fullHeight = rect.height + 1 + bodyHeight;

    setState(() => _opened = true);
    await Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierDismissible: true,
        barrierColor: Colors.black.withValues(alpha: 0.18),
        barrierLabel: 'Language / 언어',
        transitionDuration: const Duration(milliseconds: 420),
        reverseTransitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (routeContext, anim, _) {
          final spring = CurvedAnimation(parent: anim, curve: Curves.easeOutBack, reverseCurve: Curves.easeInOutCubic);
          final fade = CurvedAnimation(parent: anim, curve: const Interval(0.3, 1.0, curve: Curves.easeOut), reverseCurve: const Interval(0.0, 0.5));
          return AnimatedBuilder(
            animation: anim,
            builder: (context, _) {
              final t = spring.value;
              final w = rect.width + (menuWidth - rect.width) * t;
              final h = rect.height + (fullHeight - rect.height) * t;
              final left = math.max(8.0, rect.right - w);
              final radius = rect.height / 2 + (26 - rect.height / 2) * t.clamp(0.0, 1.0);
              final c = anim.value.clamp(0.0, 1.0);
              final cur = L.lang.value;
              return Stack(children: [
                Positioned(
                  left: left,
                  top: rect.top,
                  width: w,
                  height: math.max(h, rect.height),
                  child: Material(
                    color: Colors.transparent,
                    child: Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: Color.lerp(_kPillBg, _kIslandBg, c),
                        borderRadius: BorderRadius.circular(radius),
                        border: Border.all(color: Color.lerp(_kPillLine, AppPalette.menuLine, c)!),
                        boxShadow: [BoxShadow(color: Color.fromRGBO(10, 27, 48, 0.32 * c), blurRadius: 26 * c, offset: Offset(0, 12 * c))],
                      ),
                      child: Stack(clipBehavior: Clip.hardEdge, children: [
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 0,
                          height: rect.height,
                          child: InkWell(
                            onTap: () => Navigator.of(routeContext).pop(),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(9, 5, 10, 5),
                              child: _header(cur, open: true),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          top: rect.height,
                          height: bodyHeight + 1,
                          child: Opacity(
                            opacity: fade.value.clamp(0.0, 1.0),
                            child: Transform.translate(
                              offset: Offset(0, -10 * (1 - fade.value.clamp(0.0, 1.0))),
                              child: Column(children: [
                                const Divider(height: 1, thickness: 1, color: AppPalette.menuLine),
                                Expanded(
                                  child: ListView(
                                    padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
                                    children: [
                                      for (final l in L.langs)
                                        _LangOption(
                                          nativeName: l.$2,
                                          englishName: l.$3,
                                          selected: l.$1 == cur,
                                          onTap: () {
                                            HapticFeedback.selectionClick();
                                            L.set(l.$1);
                                            Navigator.of(routeContext).pop();
                                          },
                                        ),
                                    ],
                                  ),
                                ),
                              ]),
                            ),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
              ]);
            },
          );
        },
      ),
    );
    if (mounted) setState(() => _opened = false);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: L.lang,
        builder: (context, lang, _) => Opacity(
          opacity: _opened ? 0 : 1,
          child: Tooltip(
            message: 'Language / 언어',
            child: Material(
              color: _kPillBg,
              shape: const StadiumBorder(side: BorderSide(color: _kPillLine)),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _open(context),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(9, 5, 10, 5),
                  child: IntrinsicWidth(child: _header(lang, open: false)),
                ),
              ),
            ),
          ),
        ),
      );
}

class _LangOption extends StatelessWidget {
  const _LangOption({required this.nativeName, required this.englishName, required this.selected, required this.onTap});

  final String nativeName;
  final String? englishName;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: _kOptionHeight,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 1.5),
          child: Material(
            color: selected ? AppPalette.menuCur : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(
                          nativeName,
                          style: TextStyle(color: AppPalette.menuText, fontSize: 14, height: 1.2, fontWeight: selected ? FontWeight.w800 : FontWeight.w600),
                        ),
                        if (englishName != null)
                          Text(englishName!, style: const TextStyle(color: AppPalette.menuSub, fontSize: 11, height: 1.2, fontWeight: FontWeight.w500)),
                      ]),
                    ),
                  ),
                  if (selected) const Icon(Icons.check_rounded, size: 18, color: AppPalette.menuCheck),
                ]),
              ),
            ),
          ),
        ),
      );
}

/// 티켓 상태: 예정 · 운항 중 · 지난 여행 · 취소됨 (UI_SPEC 4.6.3)
enum TicketState {
  scheduled('sScheduled', Color(0xFF215A8C), Color(0xFFE3EFFA)),
  active('sActive', Color(0xFF21653F), Color(0xFFE4F4EA)),
  closed('sClosed', Color(0xFF5B6C7E), Color(0xFFEEF1F5)),
  cancelled('sCancelled', Color(0xFF5B6C7E), Color(0xFFEEF1F5)),
  flightCancelled('sFlightCancelled', Color(0xFFC62828), Color(0xFFFDECEC)); // 항공사가 결항 처리 (v4)

  const TicketState(this.key, this.color, this.background);
  final String key;
  final Color color;
  final Color background;

  /// (시연 브랜치) 고객 앱 QR 모드 — 로그인 없이 좌석 QR로 들어옴 (UI_SPEC 7.5)
  static bool qrMode = false;

  static TicketState of(Booking b) {
    if (b.cancelled) return cancelled;
    final f = b.flight;
    if (f == null) return closed;
    return switch (f.status) {
      FlightStatus.active => active,
      FlightStatus.closed => closed,
      FlightStatus.scheduled => _past(f) ? closed : scheduled,
      FlightStatus.cancelled => flightCancelled,
    };
  }

  /// 홈의 '예정' 목록에 둘지: 예정·운항 중, 그리고 아직 날짜가 지나지 않은 결항(승객이 꼭 봐야 하므로)
  static bool showsUpcoming(Booking b) {
    final st = of(b);
    return st.upcoming || (st == flightCancelled && b.flight != null && !_past(b.flight!));
  }

  /// 예정인데 도착 시각(없으면 출발일)이 지났으면 지난 여행으로 본다
  static bool _past(Flight f) {
    if (qrMode) return false; // (시연 브랜치) QR 모드: 날짜가 지나도 리허설용 예정 편은 '비행 전'
    final end = f.arrTime ?? f.flightDate.add(const Duration(days: 1));
    return end.isBefore(DateTime.now());
  }

  bool get upcoming => this == scheduled || this == active;

  /// 승객이 직접 예약 변경: 예정이고 아직 출발 전 (v4.7)
  static bool canChange(Booking b) {
    final f = b.flight;
    return of(b) == scheduled && f != null && (f.depTime == null || f.depTime!.isAfter(DateTime.now()));
  }

  /// 내 티켓에서 삭제(숨기기): 취소한 예약 · 지난 여행만 (서버 hide_ticket과 같은 규칙).
  /// 결항 티켓은 다른 편으로 변경하거나 예약을 취소하기 전에는 지울 수 없음 (v4.8 — 처리 안 한 결항을 지워 버리던 문제)
  static bool canHide(Booking b) => const {cancelled, closed}.contains(of(b));

  /// 2시간 안에 출발하는 예정 편이면 남은 시간, 아니면 null (v4.7)
  static Duration? departsSoon(Booking b, [DateTime? now]) {
    final f = b.flight;
    if (of(b) != scheduled || f?.depTime == null) return null;
    final left = f!.depTime!.difference(now ?? DateTime.now());
    return left.isNegative || left > const Duration(hours: 2) ? null : left;
  }
}

/// 강조 테두리 색 (v4.7): 결항 = 빨강, 2시간 안 출발 = 파랑 (주황은 지연이 씀)
const kCancelRed = Color(0xFFC62828);
const kSoonBlue = Color(0xFF2F6FB0);
const kDelayOrange = Color(0xFFB26A00);

/// '지연 30분' 알약 (어두운 탑승권 위에서는 밝은 주황)
class DelayPill extends StatelessWidget {
  const DelayPill(this.flight, {super.key, this.onDark = false});
  final Flight flight;
  final bool onDark;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: onDark ? const Color(0x33FFB547) : const Color(0xFFFFF1DC), borderRadius: BorderRadius.circular(20)),
        child: Text(L.t('delayed', {'m': L.duration(flight.delay)}),
            style: TextStyle(color: onDark ? const Color(0xFFFFC46B) : kDelayOrange, fontSize: 12, fontWeight: FontWeight.w800)),
      );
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
  const RouteLine({super.key, required this.flight, this.onDark = false, this.size = 28, this.mainColor, this.subColor, this.accent});
  final Flight flight;
  final bool onDark;
  final double size;
  // (시연 브랜치) 좌석 등급별 탑승권 색 — 일등석은 글자까지 금색 (UI_SPEC 7.5-1)
  final Color? mainColor;
  final Color? subColor;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final main = mainColor ?? (onDark ? Colors.white : AppColors.navy);
    final sub = subColor ?? (onDark ? const Color(0xFFC9D8E6) : Colors.black54);
    final late = flight.delayed;
    final lateColor = onDark ? const Color(0xFFFFC46B) : kDelayOrange;
    Widget end(String? code, DateTime? t, CrossAxisAlignment a, {bool dep = false}) => Column(crossAxisAlignment: a, children: [
          Text(code ?? '---', style: TextStyle(fontSize: size, fontWeight: FontWeight.w900, color: main, letterSpacing: 0.5)),
          Text(airportCity(code, lang: L.lang.value), style: TextStyle(fontSize: 12, color: sub)),
          const SizedBox(height: 2),
          if (dep && late)
            // 지연: 바뀐 출발(주황) 옆에 처음 정한 출발(취소선)
            Text.rich(TextSpan(children: [
              TextSpan(text: L.time(airportClock(t, code)), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: lateColor)),
              TextSpan(
                text: '  ${L.time(airportClock(flight.schedDepTime, code))}',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: sub, decoration: TextDecoration.lineThrough, decorationColor: sub),
              ),
            ]))
          else
            Text(L.time(airportClock(t, code)), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: late && !dep ? lateColor : main)),
        ]);
    final dur = flight.depTime != null && flight.arrTime != null ? L.duration(flight.arrTime!.difference(flight.depTime!)) : '';
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      end(flight.origin, flight.depTime, CrossAxisAlignment.start, dep: true),
      Expanded(
        child: Padding(
          padding: EdgeInsets.only(top: size * 0.45, left: 10, right: 10),
          child: Column(children: [
            Row(children: [
              Expanded(child: Divider(color: sub, thickness: 1)),
              Icon(Icons.flight_rounded, size: 18, color: accent ?? (onDark ? AppColors.gold : AppColors.blue)),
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
    // 결항(빨강)·2시간 안 출발(주황)은 테두리를 굵게 칠해 목록에서 바로 보이게 (UI_SPEC 4.6.3, v4.7)
    final soon = TicketState.departsSoon(b);
    final alert = st == TicketState.flightCancelled && TicketState.showsUpcoming(b)
        ? kCancelRed
        : soon != null
            ? kSoonBlue
            : null;
    return Opacity(
      opacity: st.upcoming || alert != null ? 1 : 0.6,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: alert ?? AppColors.line, width: alert != null ? 2 : 1),
              boxShadow: alert != null ? [BoxShadow(color: alert.withValues(alpha: 0.16), blurRadius: 14, offset: const Offset(0, 4))] : null,
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text('${f?.flightNo ?? b.flightUid} · ${f == null ? '' : L.date(f.flightDate)}',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.black54)),
                ),
                if (f != null && f.delayed) ...[DelayPill(f), const SizedBox(width: 6)],
                StateBadge(st),
              ]),
              if (soon != null) ...[
                const SizedBox(height: 6),
                Row(children: [
                  const Icon(Icons.schedule_rounded, size: 15, color: kSoonBlue),
                  const SizedBox(width: 4),
                  Text(L.t('soon', {'t': L.duration(soon)}), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: kSoonBlue)),
                ]),
              ],
              const SizedBox(height: 10),
              if (f != null) RouteLine(flight: f),
              const SizedBox(height: 10),
              Row(children: [
                Text('${L.t('seat')} ${b.seat} · ${L.t('pnr')} ${b.pnr}',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.navy)),
                if (cabinOf(b.seat) == CabinClass.business) ...[
                  const SizedBox(width: 8),
                  // 비즈니스석 표시 (v4.9)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Color(0xFF2A2116), Color(0xFF4A3920)]),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(L.cabin('비즈니스').toUpperCase(),
                        style: const TextStyle(color: Color(0xFFE9D3A0), fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
                  ),
                ],
              ]),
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

/// 상태 표시줄(시계·배터리) 자리를 머리 띠 색으로 덮는다. 화면을 내려도 내용이 그 아래로 비치지 않게
/// (Scaffold.appBar에 넣으면 body의 위 여백이 자동으로 빠져 HeroHeader가 바로 아래에서 시작)
PreferredSizeWidget statusBarCover() => AppBar(
      toolbarHeight: 0,
      backgroundColor: AppPalette.heroA,
      systemOverlayStyle: SystemUiOverlayStyle.dark,
      elevation: 0,
      scrolledUnderElevation: 0,
      automaticallyImplyLeading: false,
    );
