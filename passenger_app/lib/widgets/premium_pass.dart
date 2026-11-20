import 'dart:math' as math;

import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../l10n.dart';
import 'boarding_pass.dart' show PassTier, passTierOf;
import 'common.dart';

/// (시연 브랜치) QR 화면의 탑승권 — UI_SPEC 7.5-1, 값은 docs/design/ticket_design.json
/// (사용자가 디자인 스튜디오 docs/design/ticket_studio.html 에서 정한 값을 그대로 옮김)
///
/// 어느 기기에서나 같은 모양이 되도록 300 × 540(세로÷가로 1.80) 캔버스에 그린 뒤 통째로 키우고 줄인다.
/// 티켓 안 글자·간격도 같은 배율이라 화면 크기에 상관없이 배치가 똑같다.
class PassDesign {
  const PassDesign({
    required this.name,
    required this.group,
    required this.bg,
    this.glow = 0,
    this.glowColor = const Color(0xFF6A3C8F),
    this.glowAt = const Alignment(0.8, -1),
    this.border,
    this.borderWidth = 0,
    this.borderGradient = false,
    this.inner = false,
    this.innerGap = 6,
    this.innerColor = Colors.white,
    this.triple = false,
    this.brackets = false,
    this.cornerColor = Colors.white,
    required this.value,
    required this.label,
    required this.sub,
    required this.accent,
    required this.dots,
    required this.chip,
    required this.chipText,
    this.priority = false,
    required this.button,
    required this.buttonText,
    this.gloss = 0,
    this.holo = 0,
    this.sparks = 0,
    this.sparkColor = Colors.white,
    this.aurora = 0,
    this.prism = 0,
    this.velvet = 0,
    this.emboss = false,
    this.parallax = false,
    this.lenti = '',
    required this.halo,
    required this.haloColor,
  });

  final String name; // 'FIRST CLASS'
  final String group; // 탑승 그룹
  final List<Color> bg; // 바탕 3색 (135°)
  final double glow; // 빛 번짐
  final Color glowColor;
  final Alignment glowAt;
  final List<Color>? border; // 단색이면 1개, 그라디언트면 4개
  final double borderWidth;
  final bool borderGradient;
  final bool inner; // 안쪽 선 (이중 테두리)
  final double innerGap;
  final Color innerColor;
  final bool triple; // 안쪽 선 한 줄 더
  final bool brackets; // 모서리 각진 꺾쇠
  final Color cornerColor;
  final Color value, label, sub, accent, dots;
  final List<Color> chip; // 좌석 칸 채움
  final Color chipText;
  final bool priority;
  final List<Color> button; // 요청 버튼 그라디언트
  final Color buttonText;
  final double gloss, holo, aurora, prism, velvet;
  final int sparks;
  final Color sparkColor;
  final bool emboss, parallax;
  final String lenti; // 숨은 글자 (기울이면 보임)
  final double halo; // 티켓 주변 빛
  final Color haloColor;

  static const first = PassDesign(
    name: 'FIRST CLASS',
    group: '1',
    bg: [Color(0xFF000000), Color(0xFF000000), Color(0xFF050505)],
    border: [Color(0xFFF6E7BE)],
    borderWidth: 2.2,
    innerGap: 3,
    innerColor: Color(0xFFD9B970),
    triple: true, // 안쪽 선이 꺼져 있으면 그리지 않음 (스튜디오와 같음)
    brackets: true,
    cornerColor: Color(0xFFD9B970),
    value: Color(0xFFE8CC86),
    label: Color(0xFFA88B4A),
    sub: Color(0xFFC2A869),
    accent: Color(0xFFF1D592),
    dots: Color(0xFFD9B970),
    chip: [Color(0xFFF6E7BE), Color(0xFFB68C3C)],
    chipText: Color(0xFF120C03),
    priority: true,
    button: [Color(0xFFF6E7BE), Color(0xFFB68C3C)],
    buttonText: Color(0xFF120C03),
    gloss: 0.8,
    sparks: 9,
    sparkColor: Color(0xFFFFE296),
    aurora: 0.35,
    emboss: true,
    parallax: true,
    lenti: 'FIRST',
    halo: 0.45,
    haloColor: Color(0xFFD9B970),
  );

  static const prestige = PassDesign(
    name: 'PRESTIGE CLASS',
    group: '2',
    bg: [Color(0xFF140B2E), Color(0xFF2C1752), Color(0xFF1B0F3A)],
    glow: 0.9,
    glowColor: Color(0xFF6A3C8F),
    glowAt: Alignment(0.8, -1),
    border: [Color(0xFFFBE3D6), Color(0xFFC88B70), Color(0xFFF2C7AF), Color(0xFF9E6450)],
    borderWidth: 3.4,
    borderGradient: true,
    inner: true,
    innerGap: 4.5,
    innerColor: Color(0xFFE7B9A0),
    triple: true,
    value: Colors.white,
    label: Color(0xFFD9B2C8),
    sub: Color(0xFFE2CFE0),
    accent: Color(0xFFF2C7AF),
    dots: Color(0xFFE7B9A0),
    chip: [Color(0xFFFBE3D6), Color(0xFFC88B70)],
    chipText: Color(0xFF2C1752),
    priority: true,
    button: [Color(0xFFFBE3D6), Color(0xFFC88B70)],
    buttonText: Color(0xFF2C1752),
    gloss: 0.55,
    aurora: 0.7,
    prism: 0.75,
    velvet: 0.4,
    emboss: true,
    parallax: true,
    halo: 0.5,
    haloColor: Color(0xFFE7B9A0),
  );

  static const economy = PassDesign(
    name: 'ECONOMY CLASS',
    group: '4',
    bg: [Color(0xFF102B48), Color(0xFF1E4976), Color(0xFF305F83)],
    value: Colors.white,
    label: Color(0xFFB9CCDD),
    sub: Color(0xFFC9D8E6),
    accent: Color(0xFFC9AA73),
    dots: Colors.white,
    chip: [Color(0xFF3A5F86), Color(0xFF2A4E75)],
    chipText: Colors.white,
    button: [Color(0xFFFFFFFF), Color(0xFFDCE7F2)],
    buttonText: Color(0xFF102B48),
    gloss: 0.5,
    holo: 0.45,
    halo: 0.45,
    haloColor: Color(0xFF7FB2E5),
  );

  static PassDesign of(PassTier t) => switch (t) {
        PassTier.first => first,
        PassTier.prestige => prestige,
        PassTier.economy => economy,
      };
}

/// QR 화면 배치 규칙 (UI_SPEC 7.5) — 여백은 최소값, 티켓은 비율 고정
class PassScreenRule {
  static const ratio = 1.8; // 세로 ÷ 가로 (모든 기기 같음)
  static const maxWidth = 400.0;
  static const gapTop = 45.0, gapBottom = 117.0, gapSide = 48.0;
  static const scrollBelow = 380.0; // 티켓 높이가 이보다 낮으면(폰 가로) 스크롤로

  /// 배너 아래 남은 영역 [area]에 놓을 티켓 크기와 위쪽 여백. scroll = 화면이 너무 낮아 스크롤
  static ({Size ticket, double top, bool scroll}) layout(Size area) {
    final availW = area.width - gapSide * 2, availH = area.height - gapTop - gapBottom;
    var w = math.min(math.min(availW, maxWidth), availH / ratio);
    if (w * ratio < scrollBelow) {
      w = math.max(120.0, math.min(math.min(availW, maxWidth), 340.0));
      return (ticket: Size(w, w * ratio), top: gapTop, scroll: true);
    }
    final h = w * ratio;
    return (ticket: Size(w, h), top: gapTop + (availH - h) / 2, scroll: false);
  }
}

/// 카드 위를 끌 때는 부모 스크롤보다 먼저 잡아서 바로 기울어지게 (홀로 티켓과 같음).
/// 단 요청 버튼 위에서 누르면 바로 가져가지 않는다 → 버튼 누르기가 먼저 (안 그러면 버튼이 눌리지 않음)
class _PassPanRecognizer extends PanGestureRecognizer {
  _PassPanRecognizer(this.onButton);
  final bool Function(Offset global) onButton;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    if (!onButton(event.position)) resolve(GestureDisposition.accepted);
  }
}

class PremiumPass extends StatefulWidget {
  const PremiumPass({
    super.key,
    required this.booking,
    this.aircraftModel,
    required this.onRequest,
    @visibleForTesting this.debugTilt,
  });

  final Booking booking;
  final String? aircraftModel;

  /// 요청 버튼 (운항 중일 때만 불림). 누른 버튼의 context를 넘김 → 그 자리에서 화면이 펼쳐짐
  final void Function(BuildContext from) onRequest;
  final Offset? debugTilt;

  /// 캔버스 크기 (세로÷가로 1.80)
  static const canvas = Size(300, 540);

  @override
  State<PremiumPass> createState() => _PremiumPassState();
}

class _PremiumPassState extends State<PremiumPass> with SingleTickerProviderStateMixin {
  static const _maxTilt = 12 * math.pi / 180;
  Offset _drag = Offset.zero, _start = Offset.zero, _from = Offset.zero;
  final _buttonKey = GlobalKey();

  /// 화면 좌표 [p]가 요청 버튼 위인지
  bool _onButton(Offset p) {
    final box = _buttonKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return false;
    final local = box.globalToLocal(p);
    return (Offset.zero & box.size).contains(local);
  }
  late final AnimationController _release = AnimationController(vsync: this, duration: const Duration(milliseconds: 450))
    ..addListener(() => setState(() => _drag = Offset.lerp(_from, Offset.zero, Curves.easeOutBack.transform(_release.value))!));

  @override
  void dispose() {
    _release.dispose();
    super.dispose();
  }

  bool get _still => MediaQuery.of(context).disableAnimations;

  Size get _half {
    final s = context.size ?? const Size(300, 540);
    // 카드 폭(높이)의 35%만 끌어도 끝까지 기울게 (스튜디오와 같음)
    return Size(math.max(s.width * 0.35, 1), math.max(s.height * 0.35, 1));
  }

  void _onStart(Offset p) {
    _release.stop();
    _start = p - Offset(_drag.dx * _half.width, _drag.dy * _half.height);
  }

  void _onMove(Offset p) {
    if (_still) return;
    final d = p - _start;
    setState(() => _drag = Offset((d.dx / _half.width).clamp(-1.0, 1.0), (d.dy / _half.height).clamp(-1.0, 1.0)));
  }

  void _onEnd() {
    _from = _drag;
    _release.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final drag = widget.debugTilt ?? (_still ? Offset.zero : _drag);
    // 효과 좌표: 끈 방향의 반대 (스튜디오의 --x, --y)
    final t = Offset(-drag.dx, -drag.dy);
    final d = PassDesign.of(passTierOf(widget.booking.seat));
    // 기울기 방향은 스튜디오(CSS rotateY(x)·rotateX(-y), x·y = 끈 방향의 반대)와 같게:
    // 끈 쪽 가장자리가 앞으로 나오고 반대쪽이 뒤로 눕는다 → 패럴랙스로 움직이는 글자가 카드 '안쪽'에 있는 것처럼 보임.
    // (예전 홀로 티켓은 반대 — 끈 반대쪽이 들림. 그대로 옮겼더니 글자가 튀어나와 보였음)
    final tilt = Matrix4.identity()
      ..setEntry(3, 2, 0.0012)
      ..rotateX(-drag.dy * _maxTilt)
      ..rotateY(drag.dx * _maxTilt);

    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        _PassPanRecognizer: GestureRecognizerFactoryWithHandlers<_PassPanRecognizer>(() => _PassPanRecognizer(_onButton), (r) {
          r.onStart = (e) => _onStart(e.localPosition);
          r.onUpdate = (e) => _onMove(e.localPosition);
          r.onEnd = (_) => _onEnd();
          r.onCancel = _onEnd;
        }),
      },
      child: Transform(
        alignment: Alignment.center,
        transform: tilt,
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox.fromSize(size: PremiumPass.canvas, child: _Ticket(design: d, t: t, booking: widget.booking, aircraft: widget.aircraftModel, onRequest: widget.onRequest, buttonKey: _buttonKey)),
        ),
      ),
    );
  }
}

/// 캔버스(300×540) 위의 티켓 한 장
class _Ticket extends StatelessWidget {
  const _Ticket({required this.design, required this.t, required this.booking, required this.aircraft, required this.onRequest, required this.buttonKey});
  final Key buttonKey;
  final PassDesign design;
  final Offset t; // 효과 기울기 (-1~1)
  final Booking booking;
  final String? aircraft;
  final void Function(BuildContext from) onRequest;

  static const radius = 10.0, notchR = 12.0, cut = 0.69;

  @override
  Widget build(BuildContext context) {
    final d = design;
    const size = PremiumPass.canvas;
    final bw = d.border == null ? 0.0 : d.borderWidth;
    final innerW = size.width - bw * 2, innerH = size.height - bw * 2;
    final notchY = bw + innerH * cut;
    // 글자 배율: 안쪽 폭 326 기준 × 0.88 (스튜디오와 같음) → 내용은 이 배율로 그린 논리 크기
    final z = math.min(1.08, innerW / 326) * 0.88;
    final g = math.min(1.0, t.distance * 1.6); // 기울인 정도 (광택 세기)

    return Stack(clipBehavior: Clip.none, children: [
      // 티켓 주변 빛 + 그림자 (구멍을 자르지 않도록 바깥에)
      Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(radius), boxShadow: [
            const BoxShadow(color: Color(0x73000000), blurRadius: 22, offset: Offset(0, 14)),
            if (d.halo > 0) BoxShadow(color: d.haloColor.withValues(alpha: 0.25 + d.halo * 0.5), blurRadius: 8 + d.halo * 22),
          ]),
        ),
      ),
      ClipPath(
        clipper: _TicketClipper(radius, notchY, notchR),
        child: Stack(children: [
          // 바탕
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: d.bg, begin: Alignment.topLeft, end: Alignment.bottomRight),
              ),
            ),
          ),
          if (d.glow > 0)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(center: d.glowAt, radius: 1.0, colors: [d.glowColor.withValues(alpha: d.glow), d.glowColor.withValues(alpha: 0)], stops: const [0, 0.55]),
                ),
              ),
            ),
          // 무지개 홀로 (색조만 바뀜)
          if (d.holo > 0)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  backgroundBlendMode: BlendMode.color,
                  gradient: LinearGradient(
                    transform: GradientRotation((120 + t.dx * 40) * math.pi / 180),
                    colors: [
                      for (final c in const [Color(0xFFFF8FD8), Color(0xFFFFE78A), Color(0xFF8FFFD2), Color(0xFF8FD3FF), Color(0xFFC59BFF), Color(0xFFFF8FD8)])
                        // CSS의 '색조 섞기 + 투명도'보다 Flutter의 색조 섞기가 훨씬 진하게 나와 절반 정도로 (화면 비교로 맞춤)
                        c.withValues(alpha: d.holo * 0.4),
                    ],
                  ),
                ),
              ),
            ),
          // 내용
          Positioned(
            left: bw,
            top: bw,
            width: innerW,
            height: innerH,
            child: FittedBox(
              fit: BoxFit.fill,
              child: SizedBox(
                width: innerW / z,
                height: innerH / z,
                child: Transform.translate(
                  offset: d.parallax ? Offset(t.dx * -6, t.dy * -4) : Offset.zero,
                  child: _Content(design: d, t: t, booking: booking, aircraft: aircraft, onRequest: onRequest, cut: cut, buttonKey: buttonKey),
                ),
              ),
            ),
          ),
          // 내용 위 효과들
          if (d.velvet > 0) _layer(BlendMode.screen, RadialGradient(center: Alignment(-t.dx * 0.8, -0.2 - t.dy * 0.8), radius: 0.8, colors: [Color.fromRGBO(255, 170, 220, 0.3 * d.velvet), const Color(0x00FFAADC)])),
          if (d.aurora > 0) ...[
            _layer(BlendMode.screen, RadialGradient(center: Alignment(-0.5 - t.dx * 0.6, -0.4 - t.dy * 0.4), radius: 0.7, colors: [const Color(0xFF50FFC8).withValues(alpha: 0.5 * d.aurora), const Color(0x0050FFC8)])),
            _layer(BlendMode.screen, RadialGradient(center: Alignment(0.4 - t.dx * 0.5, 0.2 - t.dy * 0.5), radius: 0.8, colors: [const Color(0xFFAA5AFF).withValues(alpha: 0.55 * d.aurora), const Color(0x00AA5AFF)])),
            _layer(BlendMode.screen, RadialGradient(center: Alignment(0.1 + t.dx * 0.7, -0.6 + t.dy * 0.6), radius: 0.6, colors: [const Color(0xFFFF78BE).withValues(alpha: 0.45 * d.aurora), const Color(0x00FF78BE)])),
          ],
          if (d.prism > 0)
            _layer(
              BlendMode.screen,
              SweepGradient(
                center: Alignment(-t.dx * 0.6, -t.dy * 0.6),
                transform: GradientRotation(t.dx * 120 * math.pi / 180),
                colors: [
                  for (final c in const [Color(0xFFFF0050), Color(0xFFFFC800), Color(0xFF00FF8C), Color(0xFF008CFF), Color(0xFFC800FF), Color(0xFFFF0050)])
                    c.withValues(alpha: 0.22 * d.prism),
                ],
              ),
            ),
          if (d.lenti.isNotEmpty)
            Positioned.fill(
              child: IgnorePointer(
                child: Center(
                  child: Opacity(
                    opacity: ((t.dx.abs() - 0.45) * 2.5).clamp(0.0, 1.0),
                    child: Text(d.lenti, style: TextStyle(fontSize: 56 * z, fontWeight: FontWeight.w900, letterSpacing: 10 * z, color: d.accent.withValues(alpha: 0.18))),
                  ),
                ),
              ),
            ),
          if (d.sparks > 0 && t != Offset.zero) ..._sparks(size, d),
          // 흰 광택 (기울일 때만)
          if (d.gloss > 0 && g > 0) ...[
            _layer(null, RadialGradient(center: Alignment(-t.dx * 1.1, -t.dy * 1.1), radius: 0.6, colors: [Color.fromRGBO(255, 255, 255, 0.3 * d.gloss * g), Color.fromRGBO(255, 255, 255, 0.05 * d.gloss * g), const Color(0x00FFFFFF)], stops: const [0, 0.35, 1])),
            _layer(null, LinearGradient(
              begin: Alignment(-1 + t.dx * 0.6, -1),
              end: Alignment(1 + t.dx * 0.6, 0.6),
              colors: [const Color(0x00FFFFFF), Color.fromRGBO(255, 255, 255, 0.16 * d.gloss * g), const Color(0x00FFFFFF)],
              stops: const [0.38, 0.46, 0.54],
            )),
          ],
          // 테두리·안쪽 선·모서리 장식 (반원 홈 자리는 위 ClipPath가 잘라 냄 → 홈에는 테두리가 없음)
          Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _BorderPainter(d, radius)))),
        ]),
      ),
    ]);
  }

  static Widget _layer(BlendMode? mode, Gradient g) => Positioned.fill(
        child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(backgroundBlendMode: mode, gradient: g))),
      );

  /// 금가루 반짝임: 자리는 고정, 기울기에 따라 하나씩 반짝 (스튜디오와 같은 식)
  List<Widget> _sparks(Size size, PassDesign d) => [
        for (var i = 0; i < d.sparks; i++)
          () {
            final r1 = ((math.sin(i * 12.9898) * 43758.5453) % 1).abs(), r2 = ((math.sin(i * 78.233) * 12345.678) % 1).abs();
            final v = math.sin(i * 2.39 + t.dx * 5 + t.dy * 4);
            final o = math.pow(math.max(0, v), 6).toDouble();
            return Positioned(
              left: size.width * (r1 * 0.94 + 0.03),
              top: size.height * (r2 * 0.90 + 0.05),
              child: IgnorePointer(
                child: Opacity(
                  opacity: o.clamp(0.0, 1.0),
                  child: Container(
                    width: 3,
                    height: 3,
                    decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: [BoxShadow(color: d.sparkColor.withValues(alpha: 0.9), blurRadius: 6, spreadRadius: 2)]),
                  ),
                ),
              ),
            );
          }(),
      ];
}

/// 티켓 모양: 둥근 사각형에서 절취선 양옆 반원을 파냄
class _TicketClipper extends CustomClipper<Path> {
  _TicketClipper(this.radius, this.notchY, this.notchR);
  final double radius, notchY, notchR;

  @override
  Path getClip(Size size) {
    final card = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)));
    final holes = Path()
      ..addOval(Rect.fromCircle(center: Offset(0, notchY), radius: notchR))
      ..addOval(Rect.fromCircle(center: Offset(size.width, notchY), radius: notchR));
    return Path.combine(PathOperation.difference, card, holes);
  }

  @override
  bool shouldReclip(covariant _TicketClipper old) => old.notchY != notchY || old.radius != radius;
}

class _BorderPainter extends CustomPainter {
  _BorderPainter(this.d, this.radius);
  final PassDesign d;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final b = d.border;
    if (b != null && d.borderWidth > 0) {
      final r = RRect.fromRectAndRadius((Offset.zero & size).deflate(d.borderWidth / 2), Radius.circular(radius - d.borderWidth / 2));
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = d.borderWidth;
      if (d.borderGradient && b.length >= 4) {
        p.shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [b[0], b[1], b[2], b[3], b[0]], stops: const [0, 0.3, 0.55, 0.8, 1])
            .createShader(Offset.zero & size);
      } else {
        p.color = b.first;
      }
      canvas.drawRRect(r, p);
    }
    if (d.inner) {
      final p1 = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = d.innerColor;
      canvas.drawRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(d.innerGap), Radius.circular(math.max(4, radius - d.innerGap))), p1);
      if (d.triple) {
        final g2 = d.innerGap + 3.5;
        final p2 = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.6
          ..color = d.innerColor.withValues(alpha: 0.7);
        canvas.drawRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(g2), Radius.circular(math.max(4, radius - g2))), p2);
      }
    }
    if (d.brackets) {
      // 네 모서리 각진 꺾쇠 (34×34, 가장자리에서 8)
      final strong = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = d.cornerColor;
      final soft = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = d.cornerColor.withValues(alpha: 0.5);
      for (final (sx, sy) in const [(1.0, 1.0), (-1.0, 1.0), (1.0, -1.0), (-1.0, -1.0)]) {
        final ox = sx > 0 ? 8.0 : size.width - 8, oy = sy > 0 ? 8.0 : size.height - 8;
        Offset q(double x, double y) => Offset(ox + sx * x, oy + sy * y);
        canvas.drawPath(Path()..moveTo(q(3, 20).dx, q(3, 20).dy)..lineTo(q(3, 3).dx, q(3, 3).dy)..lineTo(q(20, 3).dx, q(20, 3).dy), strong);
        canvas.drawPath(Path()..moveTo(q(8, 26).dx, q(8, 26).dy)..lineTo(q(8, 8).dx, q(8, 8).dy)..lineTo(q(26, 8).dx, q(26, 8).dy), soft);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BorderPainter old) => old.d != d;
}

/// 티켓 안 내용 (논리 크기, 스튜디오 px 그대로)
class _Content extends StatelessWidget {
  const _Content({required this.design, required this.t, required this.booking, required this.aircraft, required this.onRequest, required this.cut, required this.buttonKey});
  final Key buttonKey;
  final PassDesign design;
  final Offset t;
  final Booking booking;
  final String? aircraft;
  final void Function(BuildContext from) onRequest;
  final double cut;

  @override
  Widget build(BuildContext context) {
    final d = design, b = booking, f = b.flight!;
    final st = TicketState.of(b);
    final active = st == TicketState.active;
    final emboss = d.emboss
        ? [
            Shadow(offset: Offset(t.dx * -2, t.dy * -2), color: const Color(0x59FFFFFF)),
            Shadow(offset: Offset(t.dx * 2 + 1, t.dy * 2 + 2), blurRadius: 3, color: const Color(0x99000000)),
          ]
        : null;
    TextStyle lbl([double s = 9.5]) => TextStyle(fontSize: s, fontWeight: FontWeight.w700, letterSpacing: 1.1, color: d.label);
    TextStyle val([double s = 17]) => TextStyle(fontSize: s, fontWeight: FontWeight.w800, color: d.value, shadows: emboss, height: 1.15);
    Widget one(String text, TextStyle style) => Text(text, maxLines: 1, softWrap: false, overflow: TextOverflow.visible, style: style);
    Widget field(String k, String v, {bool big = false}) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          one(k, lbl()),
          const SizedBox(height: 4),
          one(v, big ? val(19).copyWith(letterSpacing: -0.2) : val()),
        ]);
    final seatChip = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      one(L.t('seat'), lbl()),
      const SizedBox(height: 4),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: d.chip, begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: d.accent),
        ),
        child: one(b.seat, TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: d.chipText, height: 1.3)),
      ),
    ]);
    // 3열 (1.15 : 1.2 : 0.75)
    Widget row(List<Widget> cells) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 115, child: cells[0]),
          const SizedBox(width: 12),
          Expanded(flex: 120, child: cells[1]),
          const SizedBox(width: 12),
          Expanded(flex: 75, child: cells.length > 2 ? cells[2] : const SizedBox()),
        ]);
    final dep = airportClock(f.depTime, f.origin);
    final boarding = f.depTime == null ? '--:--' : L.time(airportClock(f.depTime!.subtract(const Duration(minutes: 40)), f.origin));
    final dur = f.depTime != null && f.arrTime != null ? L.duration(f.arrTime!.difference(f.depTime!)) : '';
    final code = TextStyle(fontSize: 34, fontWeight: FontWeight.w900, height: 1, color: d.value, shadows: emboss);
    final city = TextStyle(fontSize: 12, color: d.sub);
    final time = TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: d.value);

    final main = Padding(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        Row(children: [
          Expanded(child: one(d.name, TextStyle(fontSize: 13, fontWeight: FontWeight.w900, letterSpacing: 3.4, color: d.accent))),
          StateBadge(st),
        ]),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            one(f.origin ?? '---', code),
            const SizedBox(height: 6),
            one(airportCity(f.origin, lang: L.lang.value), city),
            const SizedBox(height: 2),
            one(L.time(dep), time),
          ]),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 14, 10, 0),
              child: Column(children: [
                Row(children: [
                  Expanded(child: Container(height: 1, color: d.sub.withValues(alpha: 0.7))),
                  Icon(Icons.flight_rounded, size: 16, color: d.accent),
                  Expanded(child: Container(height: 1, color: d.sub.withValues(alpha: 0.7))),
                ]),
                const SizedBox(height: 2),
                one(dur, TextStyle(fontSize: 11, color: d.sub)),
              ]),
            ),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            one(f.destination ?? '---', code),
            const SizedBox(height: 6),
            one(airportCity(f.destination, lang: L.lang.value), city),
            const SizedBox(height: 2),
            one(L.time(airportClock(f.arrTime, f.destination)), time),
          ]),
        ]),
        _Dashes(color: d.dots),
        Column(mainAxisSize: MainAxisSize.min, children: [
          row([field(L.t('passenger'), b.passengerName.isEmpty ? '—' : b.passengerName, big: true), seatChip]),
          const SizedBox(height: 12),
          row([field(L.t('flightNo'), f.flightNo), field(L.t('dateLabel'), L.date(f.flightDate)), field(L.t('boardingGroup'), d.group)]),
          const SizedBox(height: 12),
          row([
            field(L.t('boardingTime'), boarding),
            field(L.t('aircraftType'), aircraft ?? '—'),
            field(L.t('terminal'), f.origin == 'ICN' ? L.t('termIcn') : '—'),
          ]),
        ]),
      ]),
    );

    final stub = Stack(clipBehavior: Clip.none, children: [
      Positioned(left: 14, right: 14, top: 0, child: _Dashes(color: d.dots, opacity: 0.75)),
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 10, 22, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          Row(children: [
            one(L.t('pnr'), lbl(10.5)),
            if (d.priority) ...[
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(border: Border.all(color: d.accent), borderRadius: BorderRadius.circular(6)),
                child: one('PRIORITY', TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, letterSpacing: 1.6, color: d.accent)),
              ),
            ],
            const Spacer(),
            one(b.pnr, TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: 3, color: d.accent)),
          ]),
          Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Builder(key: buttonKey, builder: (bc) => _RequestButton(design: d, enabled: active, onTap: () => onRequest(bc))),
            if (!active) ...[
              const SizedBox(height: 6),
              Text(L.t('serviceLater'), textAlign: TextAlign.center, maxLines: 2, style: TextStyle(fontSize: 11.5, color: d.sub, height: 1.3)),
            ],
          ]),
          SizedBox(height: 38, child: CustomPaint(painter: _BarcodePainter(d.value.withValues(alpha: 0.85)))),
        ]),
      ),
    ]);

    return Column(children: [
      Expanded(flex: (cut * 100).round(), child: main),
      Expanded(flex: 100 - (cut * 100).round(), child: stub),
    ]);
  }
}

class _RequestButton extends StatelessWidget {
  const _RequestButton({required this.design, required this.enabled, required this.onTap});
  final PassDesign design;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = design;
    final button = Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: d.button, begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [BoxShadow(color: Color(0x4D000000), blurRadius: 14, offset: Offset(0, 4))],
        border: const Border(top: BorderSide(color: Color(0x80FFFFFF), width: 1)),
      ),
      child: Text(L.t('serviceBtn'), maxLines: 1, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: 0.5, color: d.buttonText)),
    );
    if (!enabled) {
      // 비행 전: 흐리게 + 회색조, 누를 수 없음
      return Opacity(
        opacity: 0.42,
        child: ColorFiltered(
          colorFilter: const ColorFilter.matrix([0.6, 0.3, 0.1, 0, 0, 0.2, 0.7, 0.1, 0, 0, 0.2, 0.3, 0.5, 0, 0, 0, 0, 0, 1, 0]),
          child: button,
        ),
      );
    }
    return Semantics(button: true, child: GestureDetector(onTap: onTap, child: button));
  }
}

/// 끊긴 실선 (대시) 절취선
class _Dashes extends StatelessWidget {
  const _Dashes({required this.color, this.opacity = 0.6});
  final Color color;
  final double opacity;

  @override
  Widget build(BuildContext context) => SizedBox(height: 1.6, width: double.infinity, child: CustomPaint(painter: _DashPainter(color.withValues(alpha: opacity))));
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = size.height;
    const dash = 5.0, gap = 4.0;
    for (var x = 0.0; x < size.width; x += dash + gap) {
      canvas.drawLine(Offset(x, size.height / 2), Offset(math.min(x + dash, size.width), size.height / 2), p);
    }
  }

  @override
  bool shouldRepaint(covariant _DashPainter old) => old.color != color;
}

/// 바코드 (장식) — 스튜디오와 같은 굵기 반복
class _BarcodePainter extends CustomPainter {
  _BarcodePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    const bars = [(0.0, 2.0), (4.0, 1.0), (8.0, 3.0)]; // 13px 마다 (시작, 굵기)
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(3)));
    for (var x = 0.0; x < size.width; x += 13) {
      for (final (s, w) in bars) {
        canvas.drawRect(Rect.fromLTWH(x + s, 0, w, size.height), p);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BarcodePainter old) => old.color != color;
}
