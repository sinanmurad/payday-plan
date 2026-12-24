import 'package:flutter/material.dart';

/// Tasarım tuvalinden alınan renkler.
abstract final class AppColors {
  static const ground = Color(0xFFEEF3F0);
  static const ink = Color(0xFF10241C);
  static const muted = Color(0xFF40574D);
  static const line = Color(0xFFE3EAE6);
  static const border = Color(0xFFB9C8C0);
  static const green = Color(0xFF0B5D3B);
  static const deep = Color(0xFF0A3D28);
  static const onDeepMuted = Color(0xFFCFE6DA);
  static const barMuted = Color(0xFF8FA99B);
  static const warnGround = Color(0xFFFFF3EA);
  static const warnCard = Color(0xFFFFE3CF);
  static const warnLine = Color(0xFFF0BF9F);
  static const warnInk = Color(0xFF4A1D06);
  static const warnBar = Color(0xFFC2410C);
  static const warnText = Color(0xFFA8350A);
}

/// [fallback]: yalnızca ekran görüntüsü testinde; telefonda eksik harfler
/// sistem yazı tipinden gelir.
ThemeData buildTheme({List<String>? fallback}) {
  final scheme = ColorScheme.fromSeed(seedColor: AppColors.green).copyWith(
    primary: AppColors.green,
    onPrimary: Colors.white,
    surface: Colors.white,
    onSurface: AppColors.ink,
    error: AppColors.warnText,
  );
  final label = TextStyle(
    fontFamily: 'Hanken',
    fontFamilyFallback: fallback,
    fontSize: 18,
    fontWeight: FontWeight.w700,
  );
  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c, width: w),
      );
  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'Hanken',
    fontFamilyFallback: fallback,
    scaffoldBackgroundColor: AppColors.ground,
    textTheme: ThemeData.light().textTheme.apply(
          fontFamily: 'Hanken',
          fontFamilyFallback: fallback,
          bodyColor: AppColors.ink,
          displayColor: AppColors.ink,
        ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        textStyle: label,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        side: const BorderSide(color: AppColors.green, width: 2),
        textStyle: label,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(44, 48),
        textStyle: label.copyWith(fontSize: 16),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: border(AppColors.border),
      enabledBorder: border(AppColors.border),
      focusedBorder: border(AppColors.green, 2),
      errorBorder: border(AppColors.warnText),
      focusedErrorBorder: border(AppColors.warnText, 2),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.ground,
      showDragHandle: true,
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.ink,
      actionTextColor: AppColors.onDeepMuted,
    ),
  );
}
