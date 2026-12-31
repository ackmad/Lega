import 'package:flutter/material.dart';

abstract final class AppColors {
  static const background = Color(0xFFF8FAFB);
  static const surface = Color(0xFFFFFFFF);
  static const textPrimary = Color(0xFF0F172A);
  static const textSecondary = Color(0xFF64748B);
  static const textSecondaryAccessible = Color(0xFF5B677A);
  static const textOnPastel = Color(0xFF0F172A);
  static const border = Color(0xFFE2E8F0);

  static const heroMint = Color(0xFFA7F3D0);
  static const heroCyan = Color(0xFF93C5FD);
  static const heroBlue = Color(0xFFBAE6FD);

  static const soft = Color(0xFFF1F5F9);
  static const teal = Color(0xFF0D9488);
  static const tealSoft = Color(0xFFCCFBF1);
  static const toggleOn = Color(0xFF14B8A6);
  static const safePill = Color(0xFFDCFCE7);
  static const mintBorder = Color(0xFFBBF7D0);
  static const peach = Color(0xFFFFEDD5);
  static const peachBorder = Color(0xFFFED7AA);
  static const hero = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [mintBorder, heroMint, heroCyan, heroBlue],
    stops: [0, .28, .72, 1],
  );
  static const results = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [mintBorder, Color(0xFFD1FAE5), heroBlue],
    stops: [0, .35, 1],
  );
  static const welcome = LinearGradient(
    colors: [infoText, teal, safe],
    stops: [0, .6, 1],
  );
  static const safe = Color(0xFF059669);
  static const safeSurface = Color(0xFFECFDF5);
  static const caution = Color(0xFFD97706);
  static const cautionSurface = Color(0xFFFFFBEB);
  static const error = Color(0xFFDC2626);
  static const errorSurface = Color(0xFFFEE2E2);
  static const info = Color(0xFF0284C7);
  static const infoText = Color(0xFF0369A1);
  static const infoSurface = Color(0xFFE0F2FE);
}

enum CapacityLevel {
  safe(Color(0xFF10B981), AppColors.safe, Color(0xFF047857), Color(0xE6FFFFFF)),
  warning(
    Color(0xFFF59E0B),
    AppColors.caution,
    Color(0xFFB45309),
    Color(0xEBFFFFFF),
  ),
  critical(
    Color(0xFFF43F5E),
    AppColors.error,
    Color(0xFFB91C1C),
    Color(0xF0FFFFFF),
  );

  const CapacityLevel(this.start, this.end, this.text, this.background);

  final Color start, end, text, background;

  Color get dot => this == critical ? const Color(0xFFEF4444) : start;

  static CapacityLevel forUsage(double fraction) => switch (fraction) {
    >= 0.90 => critical,
    >= 0.75 => warning,
    _ => safe,
  };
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
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w800,
        color: AppColors.textPrimary,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        foregroundColor: AppColors.textPrimary,
        backgroundColor: AppColors.surface,
        side: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? AppColors.toggleOn
            : const Color(0xFFCBD5E1),
      ),
    ),
    chipTheme: const ChipThemeData(
      shape: StadiumBorder(),
      showCheckmark: false,
      backgroundColor: AppColors.surface,
      selectedColor: Color(0xFFDFF6FF),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: AppColors.textPrimary,
      ),
      side: BorderSide(color: AppColors.border),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(24)),
      ),
    ),
    cardTheme: const CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(20)),
        side: BorderSide(color: AppColors.border),
      ),
    ),
    textTheme: const TextTheme(
      headlineSmall: TextStyle(
        color: AppColors.textPrimary,
        fontSize: 24,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.48,
        height: 1.2,
      ),
      titleMedium: TextStyle(
        color: AppColors.textPrimary,
        fontSize: 16,
        fontWeight: FontWeight.w700,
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
      indicatorColor: AppColors.safePill,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          color: selected ? AppColors.teal : AppColors.textSecondary,
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          color: selected ? AppColors.teal : AppColors.textSecondary,
        );
      }),
    ),
  );
}
