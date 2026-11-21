import 'package:flutter/material.dart';

import 'theme.dart';

/// 'CABIN CARE' 글자 옆 브랜드 표시 — 토끼 승무원 얼굴 동그라미 (2026-11-22 사용자 결정, 예전 ✦ 자리, UI_SPEC 7.8)
/// 두 앱이 같이 쓴다. 글자 안에 넣을 때는 [BrandFace.span].
class BrandFace extends StatelessWidget {
  const BrandFace({super.key, this.size = 18});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(colors: [AppPalette.heroB, Color(0xFFFFFFDD)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          border: Border.all(color: Colors.white, width: size >= 18 ? 1.5 : 1.2),
          boxShadow: const [BoxShadow(color: Color(0x400B2540), blurRadius: 3, offset: Offset(0, 1))],
        ),
        child: ClipOval(child: Image.asset('assets/brand/face.png', package: 'cabin_core', fit: BoxFit.cover, filterQuality: FilterQuality.medium)),
      );

  /// Text.rich 안에 글자처럼 넣는 얼굴 (앞뒤로 조금 띄움)
  static InlineSpan span({double size = 18}) => WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 2), child: BrandFace(size: size)),
      );
}
