import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'package:cabin_core/cabin_core.dart';

import '../services/crew_auth.dart';

/// 승무원 사원증 (v4.10, UI_SPEC 4.2-1)
/// 실제 사원증 비율(세로 54:85.6)의 매끈한 진주빛 카드. 손가락으로 끌면 끈 방향의 반대쪽이 들리듯 기울고,
/// 흰 반사광과 가는 광택 띠가 기울기를 따라 움직인다(고객 앱 홀로 티켓과 같은 손동작, 무지개 대신 흰 빛).
/// 카드 안 [내 비행 일정] 버튼은 카드와 함께 기울지만 누르기는 버튼이 먼저 받는다.
class CrewBadge extends StatefulWidget {
  const CrewBadge({
    super.key,
    required this.profile,
    required this.onSchedule,
    this.photoUrl,
    @visibleForTesting this.debugTilt,
  });
  final CrewProfile profile;
  final VoidCallback onSchedule;

  /// 증명사진 주소 (없으면 이름 첫 글자, v4.11)
  final String? photoUrl;
  final Offset? debugTilt;

  static const ratio = 54 / 85.6; // 신용카드형 사원증 (가로 ÷ 세로)

  /// 기준 크기로 한 번 그린 뒤 실제 폭에 맞춰 통째로 확대·축소 → 어느 화면에서나 같은 모양 (v4.10.1)
  static const designWidth = 320.0;
  static const designHeight = designWidth / ratio;

  @override
  State<CrewBadge> createState() => _CrewBadgeState();
}

/// 카드 위를 끌면 설정 화면 스크롤보다 먼저 잡아서 바로 기울게 (버튼은 카드 위에 따로 있어 영향 없음)
class _BadgePanRecognizer extends PanGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

class _CrewBadgeState extends State<CrewBadge>
    with SingleTickerProviderStateMixin {
  static const _maxTilt = 18 * math.pi / 180; // v4.10.1: 10° → 18°
  Offset _drag = Offset.zero, _start = Offset.zero, _from = Offset.zero;
  late final AnimationController _back =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 400),
      )..addListener(
        () => setState(
          () => _drag = Offset.lerp(
            _from,
            Offset.zero,
            Curves.easeOutBack.transform(_back.value),
          )!,
        ),
      );

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  bool get _still => MediaQuery.of(context).disableAnimations;

  /// 끝까지 기우는 데 필요한 끌기 거리: 카드 폭·높이의 35% (v4.10.1, 예전 50%)
  // 손가락 위치는 기준 크기(320 폭) 좌표로 들어옴
  Size get _half =>
      const Size(CrewBadge.designWidth * 0.35, CrewBadge.designHeight * 0.35);

  void _onStart(Offset p) {
    _back.stop();
    _start = p - Offset(_drag.dx * _half.width, _drag.dy * _half.height);
  }

  void _onMove(Offset p) {
    if (_still) return;
    final d = p - _start;
    setState(
      () => _drag = Offset(
        (d.dx / _half.width).clamp(-1.0, 1.0),
        (d.dy / _half.height).clamp(-1.0, 1.0),
      ),
    );
  }

  void _onEnd() {
    _from = _drag;
    _back.forward(from: 0);
  }

  /// 끈 방향의 반대쪽 가장자리가 들리도록 (홀로 티켓과 같은 부호)
  static Matrix4 tiltMatrix(Offset t) => Matrix4.identity()
    ..setEntry(3, 2, 0.0012)
    ..rotateX(t.dy * _maxTilt)
    ..rotateY(-t.dx * _maxTilt);

  @override
  Widget build(BuildContext context) {
    final t = widget.debugTilt ?? (_still ? Offset.zero : _drag);
    final p = widget.profile;
    return AspectRatio(
      aspectRatio: CrewBadge.ratio,
      // 사원증은 카드 그래픽이라 폰의 큰 글자 설정을 그대로 키우지 않음 (넘침 방지, 기기 확인 v4.10)
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.0,
        child: Transform(
          alignment: Alignment.center,
          transform: tiltMatrix(t),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: const Color(0x2A102B48),
                  blurRadius: 24,
                  offset: Offset(t.dx * 10, 12 + t.dy * 6),
                ),
                const BoxShadow(
                  color: Color(0x14102B48),
                  blurRadius: 4,
                  offset: Offset(0, 1),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: FittedBox(
                fit: BoxFit.contain,
                child: SizedBox(
                  width: CrewBadge.designWidth,
                  height: CrewBadge.designHeight,
                  child: Stack(
                    children: [
                      // 카드 면 + 손동작 (버튼보다 아래)
                      Positioned.fill(
                        child: RawGestureDetector(
                          behavior: HitTestBehavior.opaque,
                          gestures: {
                            _BadgePanRecognizer:
                                GestureRecognizerFactoryWithHandlers<
                                  _BadgePanRecognizer
                                >(_BadgePanRecognizer.new, (r) {
                                  r.onStart = (d) => _onStart(d.localPosition);
                                  r.onUpdate = (d) => _onMove(d.localPosition);
                                  r.onEnd = (_) => _onEnd();
                                  r.onCancel = _onEnd;
                                }),
                          },
                          child: _Face(profile: p, photoUrl: widget.photoUrl),
                        ),
                      ),
                      // 광택 (누르기에 끼어들지 않음)
                      Positioned.fill(
                        child: IgnorePointer(child: _Gloss(tilt: t)),
                      ),
                      // [내 비행 일정] — 카드와 함께 기울고, 누르면 버튼이 받음. 카드 폭의 64%, 살짝 볼록 (v4.10.1)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 16,
                        child: Center(
                          child: FractionallySizedBox(
                            widthFactor: 0.64,
                            child: _RaisedButton(onTap: widget.onSchedule),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 사원증 앞면
class _Face extends StatelessWidget {
  const _Face({required this.profile, this.photoUrl});
  final CrewProfile profile;
  final String? photoUrl;

  static const _ink = AppColors.navy;
  static const _muted = Color(0xFF7A8A9B);

  @override
  Widget build(BuildContext context) {
    final p = profile;
    final (statusText, statusColor) = switch (p.status) {
      'leave' => ('휴가', const Color(0xFF7A8A9B)),
      'sick' => ('병가', const Color(0xFFE08A00)),
      _ => ('근무', const Color(0xFF21A05A)),
    };
    Widget field(String k, Widget v) => Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 62,
            child: Text(
              k,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: _muted,
                letterSpacing: 0.5,
              ),
            ),
          ),
          Expanded(
            child: DefaultTextStyle.merge(
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
              child: v,
            ),
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final photo = w * 0.32;
        return DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFF6F8FB), Color(0xFFEBEFF5), Color(0xFFDDE4EE)],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 머리 띠 + 목걸이 구멍
              Container(
                height: w * 0.27,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [AppColors.navyDark, AppColors.navyLight],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  border: Border(
                    bottom: BorderSide(color: AppColors.gold, width: 1.5),
                  ),
                ),
                child: Stack(
                  children: [
                    Align(
                      alignment: const Alignment(0, -0.62),
                      child: Container(
                        width: w * 0.22,
                        height: 9,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF2F4F7),
                          borderRadius: BorderRadius.circular(6),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x55000000),
                              blurRadius: 2,
                              offset: Offset(0, 1),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 18,
                      right: 18,
                      bottom: 12,
                      // 아주 좁은 화면이면 글자 줄 전체가 같이 줄어듦 (v4.10.1)
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: SizedBox(
                          width: math.max(w - 36, 236),
                          child: Row(
                            children: [
                              const Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(text: 'CABIN CARE '),
                                    TextSpan(
                                      text: '✦',
                                      style: TextStyle(color: AppColors.gold),
                                    ),
                                  ],
                                ),
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 2,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                'CREW',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.75),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 3,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    18,
                    16,
                    18,
                    76,
                  ), // 아래 버튼 자리
                  child: LayoutBuilder(
                    builder: (context, body) => FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.topLeft,
                      child: SizedBox(
                        width: body.maxWidth,
                        height: math.max(
                          body.maxHeight,
                          236,
                        ), // 화면이 아주 작을 때만 FittedBox가 통째로 줄임,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                // 사진 자리
                                Container(
                                  width: photo,
                                  height: photo * 1.18,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [
                                        AppColors.navyLight,
                                        AppColors.navyDark,
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: p.isPurser
                                          ? AppColors.gold
                                          : Colors.white,
                                      width: p.isPurser ? 2.5 : 2,
                                    ),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Color(0x22102B48),
                                        blurRadius: 8,
                                        offset: Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  // 증명사진 (v4.11) — 없거나 못 받으면 이름 첫 글자
                                  child: SizedBox.expand(
                                    child: photoUrl == null
                                        ? _initial(p, photo)
                                        : Image.network(
                                            photoUrl!,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, _, _) => _initial(p, photo),
                                          ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                          p.displayName,
                                          style: const TextStyle(
                                            fontSize: 24,
                                            fontWeight: FontWeight.w900,
                                            color: _ink,
                                            height: 1.1,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: p.isPurser
                                              ? const Color(0xFFF6EEDC)
                                              : const Color(0xFFE3EFFA),
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                        ),
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            p.isPurser
                                                ? '★ 사무장 · PURSER'
                                                : p.isAssistantPurser
                                                    ? '부사무장 · ASSISTANT PURSER'
                                                    : '객실승무원 · CABIN CREW',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w900,
                                              color: p.isPurser
                                                  ? const Color(0xFF8A6116)
                                                  : const Color(0xFF215A8C),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            // 칸들 + 오른쪽 사원 확인 QR (v4.10.1, 예전 바코드)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      field(
                                        '사번',
                                        Text(
                                          p.badgeNo,
                                          style: const TextStyle(
                                            letterSpacing: 1.2,
                                          ),
                                        ),
                                      ),
                                      field('소속', const Text('객실승무부')),
                                      field(
                                        '자격 기종',
                                        Text(
                                          p.qualifiedModels.isEmpty
                                              ? '모든 기종'
                                              : p.qualifiedModels.join(', '),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      field(
                                        '상태',
                                        Row(
                                          children: [
                                            Icon(
                                              Icons.circle,
                                              size: 8,
                                              color: statusColor,
                                            ),
                                            const SizedBox(width: 5),
                                            Text(statusText),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Column(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: const Color(0xFFDDE4EE),
                                        ),
                                      ),
                                      child: QrImageView(
                                        data: 'CABINCARE-CREW:${p.badgeNo}',
                                        size: w * 0.27,
                                        padding: EdgeInsets.zero,
                                        eyeStyle: const QrEyeStyle(
                                          eyeShape: QrEyeShape.square,
                                          color: Color(0xFF1F3550),
                                        ),
                                        dataModuleStyle:
                                            const QrDataModuleStyle(
                                              dataModuleShape:
                                                  QrDataModuleShape.square,
                                              color: Color(0xFF1F3550),
                                            ),
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      p.badgeNo,
                                      style: const TextStyle(
                                        fontSize: 8.5,
                                        color: _muted,
                                        letterSpacing: 1.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const Spacer(),
                            // 아래 금색 줄 + 권한 표시 (빈 공간 균형, v4.10.1)
                            Container(
                              height: 1,
                              color: AppColors.gold.withValues(alpha: 0.55),
                            ),
                            const SizedBox(height: 7),
                            const Row(
                              children: [
                                Text(
                                  'AUTHORIZED CABIN CREW',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    letterSpacing: 2.2,
                                    fontWeight: FontWeight.w800,
                                    color: _muted,
                                  ),
                                ),
                                Spacer(),
                                Text(
                                  '✦',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppColors.gold,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

Widget _initial(CrewProfile p, double photo) => Center(
      child: Text(
        p.displayName.isEmpty ? '?' : p.displayName.characters.first,
        style: TextStyle(color: Colors.white, fontSize: photo * 0.42, fontWeight: FontWeight.w900),
      ),
    );

/// 흰 광택: 들린 쪽 둥근 반사광 + 기울기를 따라 미끄러지는 가는 사선 띠
class _Gloss extends StatelessWidget {
  const _Gloss({required this.tilt});
  final Offset tilt;

  @override
  Widget build(BuildContext context) {
    final t = tilt;
    // 띠의 위치: 가만히 있으면 왼쪽 위 모서리(0.12, 머리 띠 쪽) — 이름·칸 글자를 가리지 않음.
    // 끌면 기운 정도만큼 모서리에서 오른쪽 아래로 쓸고 가고(어느 방향이든), 방향에 따라 조금 더/덜 (v4.10.1)
    final amount = math.min(1.0, t.distance);
    final c = (0.12 + amount * 0.62 - t.dx * 0.12 - t.dy * 0.08).clamp(
      -0.2,
      1.2,
    );
    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              backgroundBlendMode: BlendMode.screen,
              gradient: RadialGradient(
                center: Alignment(
                  -0.85 - t.dx * 1.2,
                  -1.05 - t.dy * 1.0,
                ), // 가만히: 왼쪽 위 모서리
                radius: 0.85,
                colors: const [
                  Color(0x5CFFFFFF),
                  Color(0x14FFFFFF),
                  Color(0x00FFFFFF),
                ],
                stops: const [0, 0.5, 1],
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              backgroundBlendMode: BlendMode.screen,
              gradient: LinearGradient(
                begin: const Alignment(-1, -1),
                end: const Alignment(1, 1),
                colors: const [
                  Color(0x00FFFFFF),
                  Color(0x00FFFFFF),
                  Color(0x70FFFFFF),
                  Color(0x00FFFFFF),
                  Color(0x00FFFFFF),
                ],
                stops: [
                  0,
                  (c - 0.09).clamp(0.0, 1.0),
                  c.clamp(0.0, 1.0),
                  (c + 0.06).clamp(0.0, 1.0),
                  1,
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 살짝 볼록한 남색 버튼: 위가 밝고 아래가 짙은 그라디언트 + 위쪽 가는 흰 빛 테두리 + 아래 그림자 (누르면 눌린 듯 그림자 줄어듦)
class _RaisedButton extends StatefulWidget {
  const _RaisedButton({required this.onTap});
  final VoidCallback onTap;

  @override
  State<_RaisedButton> createState() => _RaisedButtonState();
}

class _RaisedButtonState extends State<_RaisedButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '내 비행 일정',
    child: GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 90),
        height: 38,
        transform: Matrix4.translationValues(0, _down ? 1.5 : 0, 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(19),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF345F86), AppColors.navy, Color(0xFF0E2238)],
            stops: [0, 0.55, 1],
          ),
          border: Border(
            top: BorderSide(
              color: Colors.white.withValues(alpha: 0.35),
              width: 1,
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0x55102B48),
              blurRadius: _down ? 3 : 8,
              offset: Offset(0, _down ? 1 : 4),
            ),
            const BoxShadow(
              color: Color(0x22000000),
              blurRadius: 1,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.flight_rounded, size: 16, color: Colors.white),
            SizedBox(width: 6),
            Text(
              '내 비행 일정',
              style: TextStyle(
                color: Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
