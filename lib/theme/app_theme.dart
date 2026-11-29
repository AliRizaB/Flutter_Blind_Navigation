import 'package:flutter/material.dart';

/// Gereksinim belgesindeki taslaklara göre uygulama renkleri.
abstract class AppColors {
  /// Açık turkuaz arka plan.
  static const background = Color(0xFFE3F6F7);

  /// Koyu petrol mavisi (düğmeler, vurgular).
  static const petrol = Color(0xFF0B5566);

  static const card = Colors.white;
  static const textPrimary = Color(0xFF0F2027);
  static const textSecondary = Color(0xFF41545A);

  // Durum renkleri; her zaman bir simge ve metinle birlikte kullanılır.
  static const success = Color(0xFF1B6E3A);
  static const warning = Color(0xFF8A5A00);
  static const error = Color(0xFFB3261E);
}

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.petrol,
    primary: AppColors.petrol,
    surface: AppColors.card,
  );

  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.background,
      foregroundColor: AppColors.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    cardTheme: CardThemeData(
      color: AppColors.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFC9E6E9)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.petrol,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(56),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    materialTapTargetSize: MaterialTapTargetSize.padded,
  );
}
