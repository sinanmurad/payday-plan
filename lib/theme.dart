import 'package:flutter/material.dart';

/// Tasarım tuvalinden alınan renkler.
abstract final class AppColors {
  static const ground = Color(0xFFEEF3F3);
  static const ink = Color(0xFF0D3640);
  static const muted = Color(0xFF46636B);
  static const line = Color(0xFFE6EDEE);
  static const border = Color(0xFFA9BDC1);

  /// Eylem ve olumlu rakam.
  static const green = Color(0xFF17616E);
  static const deep = Color(0xFF0D3640);
  static const teal = Color(0xFF1F6572);
  static const onDeepMuted = Color(0xFFD3E6E9);
  static const barMuted = Color(0xFF8FA3AD);

  /// Ufkun gökyüzü, güneşi ve para yetmediğindeki gri hali.
  static const sky = Color(0xFFFFA48F);
  static const sun = Color(0xFFFFD65C);
  static const coral = Color(0xFFFF8F78);

  static const gold = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFFE48C), Color(0xFFFFC24D)],
  );

  static const lift = [
    BoxShadow(color: Color(0x0F0D3640), blurRadius: 2, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x1A0D3640), blurRadius: 24, spreadRadius: -8, offset: Offset(0, 10)),
  ];
  static const storm = Color(0xFF9DB0B9);
  static const warnGround = Color(0xFFFFEDEF);
  static const warnCard = Color(0xFFFFD5DC);
  static const warnLine = Color(0xFFF0AEBA);
  static const warnInk = Color(0xFF5A0B20);
  static const warnBar = Color(0xFFC2224A);
  static const warnText = Color(0xFFAD1A40);
}

/// Büyük rakam ve başlık yazısı.
TextStyle display(double size, {Color? color}) => TextStyle(
      fontFamily: 'Sofia',
      fontFamilyFallback: displayFallback,
      fontSize: size,
      height: 1.08,
      letterSpacing: -size * .03,
      fontWeight: FontWeight.w800,
      color: color,
    );

/// Ekran görüntüsü testinde doldurulur.
List<String>? displayFallback;

/// [fallback]: yalnızca ekran görüntüsü testinde; telefonda eksik harfler
/// sistem yazı tipinden gelir.
ThemeData buildTheme({List<String>? fallback}) {
  displayFallback = fallback;
  final scheme = ColorScheme.fromSeed(seedColor: AppColors.green).copyWith(
    primary: AppColors.deep,
    onPrimary: Colors.white,
    surface: Colors.white,
    onSurface: AppColors.ink,
    error: AppColors.warnText,
  );
  final label = TextStyle(
    fontFamily: 'Sofia',
    fontFamilyFallback: fallback,
    fontSize: 18,
    fontWeight: FontWeight.w700,
  );
  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c, width: w),
      );
  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'Sofia',
    fontFamilyFallback: fallback,
    scaffoldBackgroundColor: AppColors.ground,
    textTheme: ThemeData.light().textTheme.apply(
          fontFamily: 'Sofia',
          fontFamilyFallback: fallback,
          bodyColor: AppColors.ink,
          displayColor: AppColors.ink,
        ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        textStyle: label,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        side: const BorderSide(color: AppColors.deep, width: 2),
        textStyle: label,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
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
    chipTheme: const ChipThemeData(
      shape: StadiumBorder(),
      side: BorderSide.none,
      backgroundColor: Colors.white,
      selectedColor: Color(0xFFBFE0E0),
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.ground,
      showDragHandle: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.ink,
      actionTextColor: AppColors.onDeepMuted,
    ),
  );
}
