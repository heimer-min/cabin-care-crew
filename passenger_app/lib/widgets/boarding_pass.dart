import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/material.dart';

import '../l10n.dart';
import 'common.dart';

/// 탑승권의 좌석 등급 (시연 브랜치, UI_SPEC 7.5-1): 1–2열 일등석, 7–12열 프레스티지, 나머지 일반석
enum PassTier { first, prestige, economy }

PassTier passTierOf(String seat) {
  if (cabinOf(seat) == CabinClass.economy) return PassTier.economy;
  final row = int.tryParse(RegExp(r'^\d+').stringMatch(seat) ?? '') ?? 99;
  return row <= 2 ? PassTier.first : PassTier.prestige;
}

/// 등급별 색 묶음
class PassLook {
  const PassLook({
    required this.background,
    required this.stops,
    required this.value,
    required this.label,
    required this.sub,
    required this.accent,
    required this.dots,
    this.border,
    this.innerLine,
    this.chip,
    this.chipText,
    this.className,
    this.shadow = const Color(0x33102B48),
  });

  final List<Color> background;
  final List<double> stops;
  final Color value; // 값 글자 (편명·날짜·이름·도시 코드·시각)
  final Color label; // 칸 이름
  final Color sub; // 도시·소요 시간
  final Color accent; // ✦·비행기·좌석 라벨·광택
  final Color dots; // 절취선
  final Color? border;
  final Color? innerLine; // 안쪽 가는 테두리 (일등석)
  final List<Color>? chip; // 좌석 상자 채움 (없으면 반투명)
  final Color? chipText;
  final String? className; // 브랜드 줄 'FIRST CLASS' (없으면 BOARDING PASS)
  final Color shadow;

  bool get premium => className != null;

  // 일등석: 칠흑 검정 + 모든 글자 금색, 금박 이중 테두리
  static const first = PassLook(
    background: [Color(0xFF000000), Color(0xFF0B0A08), Color(0xFF17130C)],
    stops: [0, 0.55, 1],
    value: Color(0xFFE8CC86),
    label: Color(0xFFB8964F),
    sub: Color(0xFFC9AE72),
    accent: Color(0xFFF1D592),
    dots: Color(0xFFD9B970),
    border: Color(0xFFD9B970),
    innerLine: Color(0x59D9B970),
    chip: [Color(0xFFF6E7BE), Color(0xFFD2AE61), Color(0xFFB68C3C)],
    chipText: Color(0xFF1A1206),
    className: 'FIRST CLASS',
    shadow: Color(0x66000000),
  );

  // 프레스티지: 미드나잇 블루 + 플래티넘
  static const prestige = PassLook(
    background: [Color(0xFF0A1530), Color(0xFF16264D), Color(0xFF2B2F5E)],
    stops: [0, 0.55, 1],
    value: Colors.white,
    label: Color(0xFFA9B7CF),
    sub: Color(0xFFBCC7DA),
    accent: Color(0xFFD8DEE9),
    dots: Color(0xFFD8DEE9),
    border: Color(0x8CD8DEE9),
    chip: [Color(0xFFF4F6FA), Color(0xFFD5DCE7), Color(0xFFAEB8C8)],
    chipText: Color(0xFF1A2340),
    className: 'PRESTIGE CLASS',
    shadow: Color(0x55081230),
  );

  // 일반석: 지금 그대로 (남색)
  static const economy = PassLook(
    background: [AppColors.navyDark, AppColors.navyLight],
    stops: [0, 1],
    value: Colors.white,
    label: Color(0xFFB9CCDD),
    sub: Color(0xFFC9D8E6),
    accent: AppColors.gold,
    dots: Colors.white,
  );

  static PassLook of(PassTier t) => switch (t) {
        PassTier.first => first,
        PassTier.prestige => prestige,
        PassTier.economy => economy,
      };
}

/// 탑승권 카드. 홀로 티켓(HoloTicket)도 이 카드를 그대로 쓰고 위에 빛 층만 얹는다.
/// 구성: 브랜드 줄 → 출발·도착 → (점선) → 편명·날짜 / 탑승객·좌석 → (점선) → 예약번호 줄
/// (시연 브랜치) 좌석 등급에 따라 세 가지 — 일등석(검정·금), 프레스티지(미드나잇 블루·플래티넘), 일반석(남색) (UI_SPEC 7.5-1)
class BoardingPass extends StatelessWidget {
  const BoardingPass({super.key, required this.booking, this.shadow = true});
  final Booking booking;
  final bool shadow;

  /// 예전 비즈니스 강조색 (다른 화면에서 씀)
  static const champagne = Color(0xFFE9D3A0);

  @override
  Widget build(BuildContext context) {
    final b = booking, f = b.flight!;
    final st = TicketState.of(b);
    final tier = passTierOf(b.seat);
    final look = PassLook.of(tier);
    final prem = look.premium;
    final first = tier == PassTier.first;
    final label = TextStyle(color: look.label, fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: prem ? 1.2 : 1.0);
    final valueStyle = TextStyle(color: look.value, fontSize: 17, fontWeight: FontWeight.w800);

    Widget field(String k, String v) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(k.toUpperCase(), style: label, maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 4),
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(v, maxLines: 1, style: valueStyle)),
          ],
        );

    final content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
          child: Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'CABIN CARE '),
              TextSpan(text: '✦', style: TextStyle(color: prem ? look.accent : AppColors.gold)),
              TextSpan(
                text: prem ? '  ${look.className}' : '  ${L.t('boardingPass')}',
                style: TextStyle(color: prem ? look.accent : Colors.white70, letterSpacing: prem ? 2.4 : 1.4, fontSize: 10, fontWeight: prem ? FontWeight.w900 : null),
              ),
            ]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: first ? look.value : Colors.white, fontWeight: FontWeight.w800, letterSpacing: 2, fontSize: 12),
          ),
        ),
        const SizedBox(width: 8),
        if (f.delayed) ...[DelayPill(f, onDark: true), const SizedBox(width: 6)],
        StateBadge(st),
      ]),
      const SizedBox(height: 18),
      RouteLine(flight: f, onDark: true, size: 34, mainColor: look.value, subColor: look.sub, accent: look.accent),
      const SizedBox(height: 18),
      _Perforation(color: look.dots, strong: prem),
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
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(L.t('seat').toUpperCase(), style: label.copyWith(color: prem ? look.label : AppColors.gold)),
            const SizedBox(height: 4),
            // 상자 왼쪽 끝을 위 '날짜' 글자와 같은 세로줄에, 높이는 옆 이름 글자와 같게. 일등석·프레스티지는 금박·플래티넘을 채운 상자
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9),
              decoration: BoxDecoration(
                color: look.chip == null ? Colors.white.withValues(alpha: 0.12) : null,
                gradient: look.chip == null ? null : LinearGradient(colors: look.chip!, begin: Alignment.topLeft, end: Alignment.bottomRight),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: prem ? look.accent : AppColors.gold.withValues(alpha: 0.7)),
              ),
              child: Text(b.seat, style: TextStyle(color: look.chipText ?? Colors.white, fontSize: 17, fontWeight: FontWeight.w900, letterSpacing: 0.5)),
            ),
          ]),
        ),
      ]),
      const SizedBox(height: 16),
      _Perforation(color: look.dots, strong: prem),
      const SizedBox(height: 12),
      Row(children: [
        Text(L.t('pnr').toUpperCase(), style: label),
        if (prem) ...[
          const SizedBox(width: 10),
          // 우선 탑승 표시 (일등석·프레스티지)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(border: Border.all(color: look.accent.withValues(alpha: 0.75)), borderRadius: BorderRadius.circular(6)),
            child: Text('PRIORITY', style: TextStyle(color: look.accent, fontSize: 9.5, fontWeight: FontWeight.w900, letterSpacing: 1.6)),
          ),
        ],
        const Spacer(),
        Text(b.pnr, style: TextStyle(color: prem ? look.accent : Colors.white, fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: 3.0)),
      ]),
    ]);

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: look.background, stops: look.stops, begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(24),
        border: look.border == null ? null : Border.all(color: look.border!, width: first ? 1.4 : 1.2),
        boxShadow: shadow ? [BoxShadow(color: look.shadow, blurRadius: prem ? 24 : 18, offset: const Offset(0, 8))] : null,
      ),
      // 비스듬한 가는 광택 한 줄 (일등석 금빛, 프레스티지 은빛)
      foregroundDecoration: prem
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: LinearGradient(
                begin: const Alignment(-1, -1),
                end: const Alignment(1, 1),
                colors: [Colors.transparent, look.accent.withValues(alpha: first ? 0.13 : 0.10), Colors.transparent],
                stops: const [0.30, 0.42, 0.54],
              ),
            )
          : null,
      child: Stack(children: [
        // 일등석: 오른쪽 아래 아주 옅은 큰 ✦ 무늬
        if (first)
          Positioned(
            right: -6,
            bottom: 18,
            child: IgnorePointer(
              child: Text('✦', style: TextStyle(fontSize: 150, height: 1, color: look.accent.withValues(alpha: 0.06))),
            ),
          ),
        // 일등석: 안쪽 5px에 가는 금선 (이중 테두리)
        if (look.innerLine != null)
          Positioned.fill(
            child: IgnorePointer(
              child: Container(
                margin: const EdgeInsets.all(5),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(19), border: Border.all(color: look.innerLine!, width: 0.8)),
              ),
            ),
          ),
        Padding(padding: const EdgeInsets.fromLTRB(22, 18, 22, 18), child: content),
      ]),
    );
  }
}

/// 티켓 절취선 (둥근 점선, v4.7)
/// 예전 가로 대시(5px)는 홀로 티켓의 가는 사선 결과 겹치면 선 전체가 기울어 보였다(쵤너 착시).
/// 점은 방향이 없어 사선과 겹쳐도 기울어 보이지 않는다.
class _Perforation extends StatelessWidget {
  const _Perforation({required this.color, this.strong = false});
  final Color color;
  final bool strong;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 3,
        width: double.infinity,
        child: CustomPaint(painter: _DashPainter(color, strong)),
      );
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color, this.strong);
  final Color color;
  final bool strong;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color.withValues(alpha: strong ? 0.5 : 0.38);
    const r = 1.3, step = 7.0;
    final n = (size.width / step).floor();
    final start = (size.width - (n - 1) * step) / 2; // 양 끝 여백을 같게
    for (var i = 0; i < n; i++) {
      canvas.drawCircle(Offset(start + i * step, size.height / 2), r, p);
    }
  }

  @override
  bool shouldRepaint(covariant _DashPainter old) => old.color != color || old.strong != strong;
}
