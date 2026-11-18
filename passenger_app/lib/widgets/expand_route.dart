import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart' show DragStartBehavior;

import 'package:flutter/material.dart';

/// 누른 카드·버튼 자리에서 새 화면이 둥근 모서리로 커지며 열리는 전환 (UI_SPEC 4.6 '화면 전환 (확장)')
/// 뒤로 가면 같은 길로 줄어들어 원래 자리로 돌아간다. 아이폰은 화면 왼쪽 끝에서 밀어 뒤로 가기도 된다(손가락을 따라 줄어듦).
class ExpandRoute<T> extends PageRoute<T> {
  ExpandRoute({required this.page, required this.from, this.fromRadius = 18, this.fromColor = Colors.white});

  final Widget page;
  final Rect? from; // 누른 위젯의 화면 위치 (모르면 화면 가운데에서)
  final double fromRadius;
  final Color fromColor;

  @override
  bool get opaque => false; // 커지는 동안 뒤 화면이 보이도록
  @override
  Color? get barrierColor => null;
  @override
  String? get barrierLabel => null;
  @override
  bool get maintainState => true;
  @override
  Duration get transitionDuration => const Duration(milliseconds: 520);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 400);

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) => page;

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    final ios = Theme.of(context).platform == TargetPlatform.iOS;
    Widget withSwipe(Widget w) => ios && !isFirst ? _EdgeSwipeBack(route: this, child: w) : w;
    if (MediaQuery.disableAnimationsOf(context)) return withSwipe(FadeTransition(opacity: animation, child: child));
    final size = MediaQuery.sizeOf(context);
    final full = Offset.zero & size;
    final start = from ?? Rect.fromCenter(center: full.center, width: size.width * 0.6, height: 120);
    // 다이내믹 아일랜드처럼: 빠르게 퍼지다 끝에서 부드럽게 멈춤, 닫힐 때는 매끈하게
    final grow = CurvedAnimation(parent: animation, curve: const Cubic(0.2, 0.9, 0.25, 1.0), reverseCurve: Curves.easeInOutCubic);
    final reveal = CurvedAnimation(parent: animation, curve: const Interval(0.2, 0.75, curve: Curves.easeOut));
    final bg = Theme.of(context).scaffoldBackgroundColor;
    return withSwipe(AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        // 손가락으로 미는 중에는 곡선 없이 손가락을 그대로 따라가고, 미는 쪽(오른쪽)으로 살짝 밀려남
        final dragging = navigator?.userGestureInProgress ?? false;
        final t = dragging ? animation.value : grow.value;
        var rect = Rect.lerp(start, full, t)!;
        if (dragging) rect = rect.shift(Offset((1 - animation.value) * size.width * 0.25, 0));
        final radius = lerpDouble(fromRadius, 0, t.clamp(0.0, 1.0))!;
        return Stack(children: [
          // 뒤 화면을 살짝 어둡게
          Positioned.fill(child: IgnorePointer(child: ColoredBox(color: Colors.black.withValues(alpha: 0.12 * animation.value)))),
          Positioned.fromRect(
            rect: rect,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: ColoredBox(
                color: Color.lerp(fromColor, bg, Curves.easeOut.transform(animation.value))!,
                child: FittedBox(
                  fit: BoxFit.fitWidth,
                  alignment: Alignment.topCenter,
                  clipBehavior: Clip.hardEdge,
                  child: SizedBox.fromSize(
                    size: size,
                    child: Opacity(opacity: reveal.value, child: child),
                  ),
                ),
              ),
            ),
          ),
        ]);
      },
    ));
  }

  /// 아이폰 왼쪽 끝 스와이프용: 손가락 위치만큼 전환을 되감는다
  AnimationController get swipeController => controller!;
}

/// 아이폰 기본 화면처럼 왼쪽 가장자리(20pt)에서 오른쪽으로 밀면 뒤로 가기.
/// 절반 넘게 밀었거나 빠르게 튕기면 닫히고, 아니면 제자리로 돌아온다.
class _EdgeSwipeBack extends StatefulWidget {
  const _EdgeSwipeBack({required this.route, required this.child});
  final ExpandRoute<dynamic> route;
  final Widget child;

  @override
  State<_EdgeSwipeBack> createState() => _EdgeSwipeBackState();
}

class _EdgeSwipeBackState extends State<_EdgeSwipeBack> {
  bool _active = false;

  void _start(DragStartDetails _) {
    final nav = widget.route.navigator;
    if (nav == null || !widget.route.isCurrent || nav.userGestureInProgress) return;
    _active = true;
    nav.didStartUserGesture();
  }

  void _update(DragUpdateDetails d) {
    if (!_active) return;
    final w = MediaQuery.sizeOf(context).width;
    final c = widget.route.swipeController;
    c.value = (c.value - (d.primaryDelta ?? 0) / w).clamp(0.0, 1.0);
  }

  void _end(DragEndDetails d) {
    if (!_active) return;
    _active = false;
    final nav = widget.route.navigator!;
    final c = widget.route.swipeController;
    final v = d.primaryVelocity ?? 0;
    final close = v > 700 || (v > -700 && c.value < 0.5);
    if (close) {
      nav.pop(); // 지금 위치에서 이어서 줄어듦
    } else {
      c.animateTo(1, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
    }
    // 애니메이션이 끝난 뒤 제스처 종료를 알려 Hero 등이 제자리에 놓이게
    if (c.isAnimating) {
      late final AnimationStatusListener l;
      l = (s) {
        if (s == AnimationStatus.completed || s == AnimationStatus.dismissed) {
          c.removeStatusListener(l);
          nav.didStopUserGesture();
        }
      };
      c.addStatusListener(l);
    } else {
      nav.didStopUserGesture();
    }
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        widget.child,
        PositionedDirectional(
          start: 0,
          top: 0,
          bottom: 0,
          width: math.max(20, MediaQuery.paddingOf(context).left),
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            dragStartBehavior: DragStartBehavior.down,
            onHorizontalDragStart: _start,
            onHorizontalDragUpdate: _update,
            onHorizontalDragEnd: _end,
            onHorizontalDragCancel: () => _end(DragEndDetails(primaryVelocity: 0)),
          ),
        ),
      ]);
}

/// [from]은 누른 위젯의 BuildContext (Builder로 감싸 그 위젯의 context를 넘긴다)
Future<T?> pushExpand<T>(BuildContext from, Widget page, {double? radius, Color fromColor = Colors.white}) {
  final box = from.findRenderObject();
  Rect? rect;
  if (box is RenderBox && box.hasSize && box.attached) rect = box.localToGlobal(Offset.zero) & box.size;
  return Navigator.of(from).push<T>(ExpandRoute<T>(
    page: page,
    from: rect,
    fromRadius: radius ?? (rect == null ? 18 : rect.height / 2).clamp(0, 24).toDouble(),
    fromColor: fromColor,
  ));
}

/// 홈의 흰 티켓 카드 ↔ 티켓 상세의 탑승권 카드를 잇는 Hero 태그
String ticketHeroTag(String bookingId) => 'ticket-$bookingId';

/// 흰 카드가 날아가며 남색 탑승권으로 모양·색이 바뀌는 비행 (뒤로 가면 반대로)
Widget ticketFlightShuttle(
  BuildContext flightContext,
  Animation<double> animation,
  HeroFlightDirection direction,
  BuildContext fromHeroContext,
  BuildContext toHeroContext,
) {
  // push: from=홈 카드, to=탑승권 / pop: from=탑승권, to=홈 카드. animation 값은 0=홈 카드, 1=탑승권
  final cardCtx = direction == HeroFlightDirection.push ? fromHeroContext : toHeroContext;
  final passCtx = direction == HeroFlightDirection.push ? toHeroContext : fromHeroContext;
  final card = (cardCtx.widget as Hero).child;
  final pass = (passCtx.widget as Hero).child;
  Size sizeOf(BuildContext c) {
    final b = c.findRenderObject();
    return b is RenderBox && b.hasSize ? b.size : const Size(360, 200);
  }

  final cardSize = sizeOf(cardCtx), passSize = sizeOf(passCtx);
  Widget layer(Widget w, Size s, double opacity) => Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: FittedBox(
          fit: BoxFit.fitWidth,
          alignment: Alignment.topCenter,
          clipBehavior: Clip.hardEdge,
          child: SizedBox.fromSize(size: s, child: w),
        ),
      );
  return Material(
    type: MaterialType.transparency,
    child: AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = animation.value;
        return ClipRRect(
          borderRadius: BorderRadius.circular(lerpDouble(18, 24, t)!),
          // 두 카드가 각자의 배경(흰색·남색)을 가지고 있어 겹쳐 사라지고 나타나며 색이 이어진다
          child: Stack(fit: StackFit.expand, children: [
            layer(card, cardSize, 1 - const Interval(0.15, 0.6).transform(t)),
            layer(pass, passSize, const Interval(0.2, 0.65).transform(t)),
          ]),
        );
      },
    ),
  );
}
