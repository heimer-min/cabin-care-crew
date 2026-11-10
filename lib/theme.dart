import 'package:flutter/material.dart';

/// 승객 웹과 같은 색 체계 (남색 + 골드)
class AppColors {
  static const navy = Color(0xFF142F4E);
  static const navyDark = Color(0xFF102B48);
  static const navyLight = Color(0xFF305F83);
  static const blue = Color(0xFF295D88);
  static const gold = Color(0xFFC9AA73);
  static const line = Color(0xFFDCE5ED);
  static const late = Color(0xFFE08A00);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: AppColors.navy, primary: AppColors.navy);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: const Color(0xFFF1F3F7),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.navy,
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.navy,
        minimumSize: const Size.fromHeight(48),
        side: const BorderSide(color: AppColors.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
  );
}
