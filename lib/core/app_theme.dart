import 'package:flutter/material.dart';

abstract final class AppColors {
  static const background = Color(0xFFF8FAFB);
  static const surface = Color(0xFFFFFFFF);
  static const textPrimary = Color(0xFF111827);
  static const textSecondary = Color(0xFF64748B);
  static const textSecondaryAccessible = Color(0xFF5B677A);
  static const textOnPastel = Color(0xFF0F172A);
  static const border = Color(0xFFE2E8F0);

  static const heroMint = Color(0xFFA7F3D0);
  static const heroCyan = Color(0xFF7DD3FC);
  static const heroBlue = Color(0xFFBAE6FD);

  static const safe = Color(0xFF059669);
  static const safeSurface = Color(0xFFECFDF5);
  static const caution = Color(0xFFD97706);
  static const cautionSurface = Color(0xFFFFFBEB);
  static const error = Color(0xFFDC2626);
  static const errorSurface = Color(0xFFFEF2F2);
  static const info = Color(0xFF0284C7);
  static const infoText = Color(0xFF0369A1);
  static const infoSurface = Color(0xFFF0F9FF);
}

ThemeData buildAppTheme() {
  final colorScheme = ColorScheme.fromSeed(
    seedColor: AppColors.info,
    brightness: Brightness.light,
    surface: AppColors.surface,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: colorScheme.copyWith(
      primary: AppColors.infoText,
      onPrimary: Colors.white,
      secondary: AppColors.safe,
      error: AppColors.error,
      surface: AppColors.surface,
      onSurface: AppColors.textPrimary,
      outline: AppColors.border,
    ),
    scaffoldBackgroundColor: AppColors.background,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.background,
      foregroundColor: AppColors.textPrimary,
      centerTitle: false,
    ),
    textTheme: const TextTheme(
      headlineSmall: TextStyle(
        color: AppColors.textPrimary,
        fontSize: 24,
        fontWeight: FontWeight.w700,
        height: 1.2,
      ),
      titleMedium: TextStyle(
        color: AppColors.textPrimary,
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 1.3,
      ),
      bodyLarge: TextStyle(
        color: AppColors.textPrimary,
        fontSize: 16,
        height: 1.45,
      ),
      bodyMedium: TextStyle(
        color: AppColors.textSecondaryAccessible,
        fontSize: 14,
        height: 1.4,
      ),
      labelMedium: TextStyle(
        color: AppColors.textSecondaryAccessible,
        fontSize: 13,
        height: 1.3,
      ),
    ),
    dividerColor: AppColors.border,
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.transparent,
      indicatorColor: AppColors.safeSurface,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          color: selected ? AppColors.textPrimary : AppColors.textSecondary,
          fontSize: 12,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          color: selected ? AppColors.safe : AppColors.textSecondary,
        );
      }),
    ),
  );
}
