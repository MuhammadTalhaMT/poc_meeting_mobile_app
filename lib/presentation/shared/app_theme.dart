import 'package:flutter/material.dart';

class BurjColors {
  BurjColors._();

  // Primary
  static const Color primary = Color(0xFF137FEC);

  // Background
  static const Color deepNavy = Color(0xFF101922);

  // Accent (alias for primary for backward compatibility)
  static const Color accentCyan = Color(0xFF137FEC);
  static const Color accentViolet = Color(0xFF64748B);

  // Semantic
  static const Color success = Color(0xFF10B981);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFEF4444);
  static const Color info = Color(0xFF40C4FF);

  // Surfaces (cards)
  static const Color surface = Color(0xFF0F172A);
  static const Color surfaceBorder = Color(0xFF1E293B);

  // Glass surfaces
  static Color glassFill = const Color(0xFF0F172A).withValues(alpha: 0.5);
  static Color glassFillNested = const Color(0xFF1E293B).withValues(alpha: 0.4);
  static Color glassBorder = const Color(0xFF1E293B);

  // Text
  static const Color textPrimary = Color(0xFFF1F5F9);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textHint = Color(0xFF64748B);
}

class BurjTypography {
  BurjTypography._();

  static const TextStyle headline = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w700,
    color: Colors.white,
  );

  static const TextStyle title = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    color: Colors.white,
  );

  static const TextStyle subtitle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: Colors.white,
  );

  static const TextStyle body = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 1.6,
  );

  static const TextStyle caption = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
  );

  static const TextStyle small = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w400,
  );
}

class BurjBlur {
  BurjBlur._();

  static const double card = 8;
  static const double nested = 6;
  static const double navBar = 10;
  static const double appBar = 10;
}

class BurjRadius {
  BurjRadius._();

  static const double card = 20;
  static const double nested = 14;
  static const double chip = 24;
  static const double button = 14;
}

ThemeData buildBurjTheme() {
  return ThemeData(
    brightness: Brightness.dark,
    fontFamily: 'Inter',
    primaryColor: BurjColors.primary,
    scaffoldBackgroundColor: Colors.transparent,
    colorScheme: const ColorScheme.dark(
      primary: BurjColors.primary,
      secondary: BurjColors.accentViolet,
      surface: BurjColors.surface,
      error: BurjColors.error,
    ),
    textTheme: const TextTheme(
      headlineSmall: BurjTypography.headline,
      titleMedium: BurjTypography.title,
      titleSmall: BurjTypography.subtitle,
      bodyMedium: BurjTypography.body,
      bodySmall: BurjTypography.caption,
      labelSmall: BurjTypography.small,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      foregroundColor: Colors.white,
    ),
    bottomNavigationBarTheme: const BottomNavigationBarThemeData(
      backgroundColor: Colors.transparent,
      elevation: 0,
    ),
  );
}
