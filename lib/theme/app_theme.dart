import 'package:flutter/material.dart';

/// Flat, print-inspired palette. No gradients anywhere in the app.
class AppColors {
  const AppColors._();

  /// Warm paper background used across every screen.
  static const paper = Color(0xFFFAF8F4);

  /// Elevated surfaces (cards, sheets, inputs).
  static const surface = Color(0xFFFFFFFF);

  /// Primary text.
  static const ink = Color(0xFF17130F);

  /// Secondary text (headlines at reduced weight, summaries).
  static const inkSoft = Color(0xFF3D382F);

  /// Captions, metadata, timestamps.
  static const muted = Color(0xFF6F675D);

  /// 1px dividers and input borders.
  static const hairline = Color(0xFFE4DED4);

  /// Brand accent — masthead red.
  static const red = Color(0xFFA82B25);

  /// Very light red wash for category chips and badges.
  static const redSoft = Color(0xFFF5E6E3);
}

/// Typography tokens. Headlines are serif, UI text stays on the system sans.
class AppFonts {
  const AppFonts._();

  static const serif = 'CrimsonText';
  static const serifFallback = <String>['Georgia', 'serif'];
}

class AppTheme {
  const AppTheme._();

  static ThemeData get light {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: AppColors.paper,
      colorScheme: const ColorScheme.light(
        primary: AppColors.red,
        onPrimary: Colors.white,
        secondary: AppColors.red,
        onSecondary: Colors.white,
        surface: AppColors.paper,
        onSurface: AppColors.ink,
        error: AppColors.red,
        onError: Colors.white,
      ),
    );

    return base.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.paper,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        foregroundColor: AppColors.ink,
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.hairline,
        thickness: 1,
        space: 1,
      ),
      textTheme: base.textTheme.apply(
        bodyColor: AppColors.ink,
        displayColor: AppColors.ink,
      ),
      splashFactory: InkSparkle.splashFactory,
    );
  }
}

/// Shared serif styles, so screens don't re-declare font fallbacks.
class AppText {
  const AppText._();

  static const serifFamily = AppFonts.serif;

  static TextStyle serif(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color color = AppColors.ink,
    double height = 1.15,
    double letterSpacing = 0,
    FontStyle style = FontStyle.normal,
  }) {
    return TextStyle(
      fontFamily: AppFonts.serif,
      fontFamilyFallback: AppFonts.serifFallback,
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
      fontStyle: style,
    );
  }

  /// Small all-caps label, e.g. section eyebrows and category tags.
  static const label = TextStyle(
    fontSize: 10,
    fontWeight: FontWeight.w600,
    letterSpacing: 2.4,
    color: AppColors.muted,
  );
}
