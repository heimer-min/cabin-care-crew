import 'package:flutter/material.dart';

/// 사진이 없을 때 쓰는 기본 프로필 (메신저 기본 프로필처럼 연한 하늘빛 바탕 + 흰 사람 실루엣, UI_SPEC 4.2-1)
/// 사원증·팀원 목록에서 같은 모양을 쓴다. 크기는 부모를 꽉 채운다.
class DefaultPhoto extends StatelessWidget {
  const DefaultPhoto({super.key});

  static const top = Color(0xFFC9DAEA), bottom = Color(0xFFAFC5DA);

  @override
  Widget build(BuildContext context) => const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [top, bottom], begin: Alignment.topCenter, end: Alignment.bottomCenter),
        ),
        child: SizedBox.expand(child: CustomPaint(painter: _Silhouette())),
      );
}

class _Silhouette extends CustomPainter {
  const _Silhouette();

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height, u = s.shortestSide;
    final p = Paint()
      ..color = Colors.white
      ..isAntiAlias = true;
    // 머리
    canvas.drawCircle(Offset(w / 2, h * 0.40), u * 0.20, p);
    // 어깨 (아래로 잘리는 둥근 몸통)
    final body = Rect.fromCenter(center: Offset(w / 2, h * 0.40 + u * 0.20 + u * 0.08 + u * 0.36), width: u * 0.80, height: u * 0.72);
    canvas.save();
    canvas.clipRect(Offset.zero & s);
    canvas.drawRRect(RRect.fromRectAndCorners(body, topLeft: Radius.circular(u * 0.36), topRight: Radius.circular(u * 0.36)), p);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
