import 'dart:math' as math;

import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../l10n.dart';
import 'boarding_pass.dart';
import 'common.dart';

/// 카드 위를 끌 때는 부모 ListView 세로 스크롤보다 먼저 잡아서 상하·대각선으로도 즉시 기울어지게
class _HoloPanRecognizer extends PanGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

/// 홀로 티켓 (v3.1, 스위치 FEATURE_HOLO_TICKET) — UI_SPEC 4.6.4
/// 일반 탑승권(BoardingPass) 위에 빛 층(무지개 막·호일 결·빛 반사)을 얹고,
/// 손가락으로 끈 방향에 따라 카드를 기울이고 빛을 움직인다. (폰 기울기 센서는 쓰지 않음)
class HoloTicket extends StatefulWidget {
  const HoloTicket({super.key, required this.booking, @visibleForTesting this.debugTilt});
  final Booking booking;

  /// 테스트에서 특정 기울기의 모양을 보려고 고정 (-1~1, 끈 방향과 같은 부호)
  final Offset? debugTilt;

  @override
  State<HoloTicket> createState() => _HoloTicketState();
}

class _HoloTicketState extends State<HoloTicket> with SingleTickerProviderStateMixin {
  static const _maxCardTilt = 12 * math.pi / 180; // 카드가 기울어지는 최대 각도

  /// 끈 정도 (-1~1): 손가락이 처음 누른 곳에서 움직인 거리 ÷ 카드 폭(높이)의 절반. 왼쪽·위로 끌면 음수
  Offset _drag = Offset.zero;
  Offset _start = Offset.zero;
  Offset _dragFrom = Offset.zero;
  late final AnimationController _release = AnimationController(vsync: this, duration: const Duration(milliseconds: 400))
    ..addListener(() => setState(() => _drag = Offset.lerp(_dragFrom, Offset.zero, Curves.easeOutBack.transform(_release.value))!));

  @override
  void dispose() {
    _release.dispose();
    super.dispose();
  }

  bool get _still => MediaQuery.of(context).disableAnimations; // 애니메이션 줄이기

  void _onStart(Offset local) {
    _release.stop();
    _start = local - _toPixels(_drag); // 되돌아가는 중에 다시 잡아도 튀지 않게
  }

  void _onMove(Offset local) {
    if (_still) return;
    final half = _half;
    final d = local - _start;
    setState(() => _drag = Offset((d.dx / half.width).clamp(-1.0, 1.0), (d.dy / half.height).clamp(-1.0, 1.0)));
  }

  void _onEnd() {
    _dragFrom = _drag;
    _release.forward(from: 0);
  }

  Size get _half {
    final s = context.size ?? const Size(340, 300);
    return Size(math.max(s.width / 2, 1), math.max(s.height / 2, 1));
  }

  Offset _toPixels(Offset t) => Offset(t.dx * _half.width, t.dy * _half.height);

  /// 끈 방향의 반대쪽 가장자리가 들리도록 회전 (UI_SPEC 4.6.4)
  /// - 오른쪽→왼쪽(t.dx < 0): 오른쪽이 들림 = rotateY(+)
  /// - 아래→위(t.dy < 0): 아래쪽이 들림 = rotateX(−)
  /// (원근 setEntry(3, 2, +)에서는 z가 음수일수록 가깝게 = 들려 보임)
  static Matrix4 tiltMatrix(Offset t) => Matrix4.identity()
    ..setEntry(3, 2, 0.0012) // 원근감
    ..rotateX(t.dy * _maxCardTilt)
    ..rotateY(-t.dx * _maxCardTilt);

  @override
  Widget build(BuildContext context) {
    final t = widget.debugTilt ?? (_still ? Offset.zero : _drag);
    final live = TicketState.of(widget.booking).upcoming; // 취소·지난 여행은 빛을 약하게
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: {
          _HoloPanRecognizer: GestureRecognizerFactoryWithHandlers<_HoloPanRecognizer>(
            _HoloPanRecognizer.new,
            (r) {
              r.onStart = (d) => _onStart(d.localPosition);
              r.onUpdate = (d) => _onMove(d.localPosition);
              r.onEnd = (_) => _onEnd();
              r.onCancel = _onEnd;
            },
          ),
        },
        child: Transform(
          alignment: Alignment.center,
          transform: tiltMatrix(t),
          child: DecoratedBox(
            // 그림자는 끈 쪽으로(들린 가장자리의 반대)
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              boxShadow: [BoxShadow(color: const Color(0x44102B48), blurRadius: 22, offset: Offset(t.dx * 12, 10 + t.dy * 6))],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Stack(children: [
                BoardingPass(booking: widget.booking, shadow: false),
                Positioned.fill(child: IgnorePointer(child: _HoloLayers(tilt: t, live: live, tier: passTierOf(widget.booking.seat)))),
              ]),
            ),
          ),
        ),
      ),
      const SizedBox(height: 8),
      Text(L.t('holoHint'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: Colors.black45)),
    ]);
  }
}

/// 빛 층: 무지개 막(color+screen) · 호일 결(가는 사선) · 빛 반사(들린 쪽, screen)
class _HoloLayers extends StatelessWidget {
  const _HoloLayers({required this.tilt, required this.live, this.tier = PassTier.economy});
  final Offset tilt;
  final bool live;
  final PassTier tier; // (시연 브랜치) 일등석 금빛 · 프레스티지 은빛 · 일반석 무지개 (UI_SPEC 7.5-1)

  bool get gold => tier == PassTier.first;
  bool get silver => tier == PassTier.prestige;

  // 프레스티지: 은빛·옅은 하늘빛 띠
  static const _silver = [
    Color(0xFFF2F6FF),
    Color(0xFFBFD3FF),
    Color(0xFFE8EEFF),
    Color(0xFF9FB4E6),
    Color(0xFFF5F7FF),
    Color(0xFFF2F6FF),
  ];

  List<Color> get _band => gold ? _gold : (silver ? _silver : _rainbow);
  // 일등석은 칠흑 검정이 떠 보이지 않게 빛 층을 아주 옅게 (금빛만 은은히)
  double get _tintAlpha => gold ? 0.10 : (silver ? 0.14 : 0.42);
  double get _shineAlpha => gold ? 0.045 : (silver ? 0.10 : 0.16);

  // 비즈니스석: 샴페인·금·연금 띠
  static const _gold = [
    Color(0xFFFFF3D1),
    Color(0xFFE9C46A),
    Color(0xFFFFE7A8),
    Color(0xFFC99A3E),
    Color(0xFFFFF0C2),
    Color(0xFFFFF3D1),
  ];

  static const _rainbow = [
    Color(0xFFFF8FD8), // 분홍
    Color(0xFFFFE78A), // 노랑
    Color(0xFF8FFFD2), // 민트
    Color(0xFF8FD3FF), // 하늘
    Color(0xFFC59BFF), // 보라
    Color(0xFFFF8FD8),
  ];

  @override
  Widget build(BuildContext context) {
    final t = tilt;
    // 기울기에 따라 무지개 띠가 미끄러지도록 시작·끝 지점을 옮긴다 (mirror로 반복)
    final shift = Offset(t.dx * 1.6, t.dy * 1.6);
    return Opacity(
      opacity: live ? 1 : 0.4,
      child: Stack(children: [
        // 무지개 막 ①: 카드의 밝기는 그대로 두고 색조만 무지개로 (남색 위에서도 색이 보이게)
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              backgroundBlendMode: BlendMode.color,
              gradient: LinearGradient(
                begin: Alignment(-1.2 - shift.dx, -1.0 - shift.dy),
                end: Alignment(0.6 - shift.dx, 0.8 - shift.dy),
                colors: [for (final c in _band) c.withValues(alpha: _tintAlpha)],
                tileMode: TileMode.mirror,
              ),
            ),
          ),
        ),
        // 무지개 막 ②: 같은 띠를 살짝 밝게 얹어 반짝임
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              backgroundBlendMode: BlendMode.screen,
              gradient: LinearGradient(
                begin: Alignment(-1.2 - shift.dx, -1.0 - shift.dy),
                end: Alignment(0.6 - shift.dx, 0.8 - shift.dy),
                colors: [for (final c in _band) c.withValues(alpha: _shineAlpha)],
                tileMode: TileMode.mirror,
              ),
            ),
          ),
        ),
        // 호일 결: 아주 가는 흰 사선이 반복, 기울이면 살짝 이동
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              backgroundBlendMode: BlendMode.softLight,
              gradient: LinearGradient(
                begin: Alignment(-1 + t.dx * 0.08, -1 + t.dy * 0.08),
                end: Alignment(-0.975 + t.dx * 0.08, -0.955 + t.dy * 0.08),
                colors: gold ? const [Color(0x00FFFFFF), Color(0x14FFFFFF), Color(0x00FFFFFF)] : const [Color(0x00FFFFFF), Color(0x40FFFFFF), Color(0x00FFFFFF)],
                tileMode: TileMode.repeated,
              ),
            ),
          ),
        ),
        // 빛 반사: 들린 쪽에 흰 하이라이트 (끈 방향의 반대)
        if (live)
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                backgroundBlendMode: BlendMode.screen,
                gradient: RadialGradient(
                  center: Alignment(-t.dx * 1.1, -t.dy * 1.1),
                  radius: 0.9,
                  // 비즈니스: 흰 빛 대신 옅은 금빛 (검은 가죽이 들뜨지 않게)
                  colors: gold
                      ? const [Color(0x30FFE3A0), Color(0x0AFFE3A0), Color(0x00FFE3A0)]
                      : silver
                          ? const [Color(0x4DE6EEFF), Color(0x12E6EEFF), Color(0x00E6EEFF)]
                          : const [Color(0x66FFFFFF), Color(0x14FFFFFF), Color(0x00FFFFFF)],
                  stops: const [0, 0.45, 1],
                ),
              ),
            ),
          ),
      ]),
    );
  }
}
