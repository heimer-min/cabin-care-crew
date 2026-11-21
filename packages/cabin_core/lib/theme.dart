import 'package:flutter/material.dart';

/// 승객 웹과 같은 색 체계 (남색 + 골드) — 글자·테두리·탑승권에 계속 씀
class AppColors {
  static const navy = Color(0xFF142F4E);
  static const navyDark = Color(0xFF102B48);
  static const navyLight = Color(0xFF305F83);
  static const blue = Color(0xFF295D88);
  static const gold = Color(0xFFC9AA73);
  static const line = Color(0xFFDCE5ED);
  static const late = Color(0xFFE08A00);
}

/// 화면 색 팔레트 — 시연 브랜치, 2026-11-21 사용자 결정 "C: 하늘색 #99CCFF + 크림 #FFFFCC"
/// (docs/design/palette.json · palette_drafts.html, UI_SPEC 7.8).
/// **색을 바꾸려면 여기 값만 고치면** 승무원 앱(보드·로그인·설정·사원증)과
/// 고객 앱 QR 요청 화면(머리 띠·버튼·바탕)이 함께 바뀐다. 탑승권 카드는 별도(ticket_design.json).
class AppPalette {
  // 머리 띠(헤더) 그라디언트: 하늘색 → 연하늘 → 크림
  static const heroA = Color(0xFF99CCFF);
  static const heroB = Color(0xFFCFE6FF);
  static const heroC = Color(0xFFFFFFCC);
  static const hero = LinearGradient(
    colors: [heroA, heroB, heroC],
    stops: [0, 0.55, 1],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
  static const onHero = Color(0xFF0B2540); // 머리 띠 위 글자·아이콘 (대비 9.2:1)
  static const onHeroSub = Color(0xFF30506F); // 머리 띠 위 보조 글자
  static const accent = Color(0xFFC49A00); // ✦ 표시 (밝은 바탕용 진한 금색)

  // 언어 알약(닫힌 모양)
  static const pillBg = Color(0x99FFFFFF); // 흰색 60%
  static const pillLine = Color(0xB3FFFFFF); // 흰색 70%
  static const pillText = Color(0xFF0B2540);
  static const pillSub = Color(0xFF30506F);

  // 펼친 언어 메뉴 (크림빛 유리)
  static const menuBg = Color(0xF7FFFFF2); // 크림 97%
  static const menuLine = Color(0xFFCFE3F7); // 테두리·구분선 (연하늘)
  static const menuText = Color(0xFF0B2540);
  static const menuSub = Color(0xFF5D6E7E); // 영어 이름
  static const menuCur = Color(0xFFFFFFCC); // 지금 고른 언어 바탕 (크림)
  static const menuCheck = Color(0xFFC49A00); // ✓ (진한 금색)

  // 화면
  static const bg = Color(0xFFFFFFF2); // 화면 바탕(아주 옅은 크림)
  static const surface = Colors.white; // 카드
  static const border = Color(0xFFE3EEDB);
  static const ink = Color(0xFF10263F);
  static const muted = Color(0xFF5D6E7E);

  // 주 버튼(로그인·요청 보내기 등)
  static const primary = Color(0xFF99CCFF);
  static const onPrimary = Color(0xFF0B2540);

  // 고른 항목 표시
  static const selectedBg = Color(0xFFEEF5FF);
  static const selectedLine = Color(0xFF5FA8F0);
  static const segOn = Color(0xFFFFFFCC);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: AppPalette.primary, primary: AppColors.navy);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppPalette.bg,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppPalette.primary,
        foregroundColor: AppPalette.onPrimary,
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.navy,
        minimumSize: const Size.fromHeight(48),
        side: const BorderSide(color: AppPalette.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
  );
}
