import 'package:flutter/material.dart';

/// Design tokens and Material 3 theme matching DESIGN.md.
class AppTokens {
  AppTokens._();

  // Light palette (iOS System Colors)
  static const Color lightPrimary = Color(0xFF007AFF);
  static const Color lightOnPrimary = Color(0xFFFFFFFF);
  static const Color lightAccent = Color(0xFF5856D6);
  static const Color lightBackground = Color(0xFFF2F2F7);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightText = Color(0xFF000000);
  static const Color lightTextMuted = Color(0xFF6C6C70);
  static const Color lightWarning = Color(0xFFFF9500);
  static const Color lightDanger = Color(0xFFFF3B30);

  // Dark palette (iOS Dark System Colors)
  static const Color darkPrimary = Color(0xFF0A84FF);
  static const Color darkOnPrimary = Color(0xFFFFFFFF);
  static const Color darkAccent = Color(0xFF5E5CE6);
  static const Color darkBackground = Color(0xFF000000);
  static const Color darkSurface = Color(0xFF1C1C1E);
  static const Color darkText = Color(0xFFFFFFFF);
  static const Color darkTextMuted = Color(0xFF98989D);
  static const Color darkWarning = Color(0xFFFF9F0A);
  static const Color darkDanger = Color(0xFFFF453A);

  // Spacing & geometry
  static const double s4 = 4;
  static const double s8 = 8;
  static const double s12 = 12;
  static const double s16 = 16;
  static const double s24 = 24;
  static const double radius = 12;
  static const double minTouchTarget = 48;

  // Map route line
  static const double routeLineWidth = 5;
  static const String routeLineHexLight = '#A8654A';
  static const String routeLineHexDark = '#D9A28A';
  static const String routeOutlineHex = '#FFFFFF';
}

class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.accent,
    required this.textMuted,
    required this.warning,
    required this.danger,
  });

  final Color accent;
  final Color textMuted;
  final Color warning;
  final Color danger;

  static const light = AppColors(
    accent: AppTokens.lightAccent,
    textMuted: AppTokens.lightTextMuted,
    warning: AppTokens.lightWarning,
    danger: AppTokens.lightDanger,
  );

  static const dark = AppColors(
    accent: AppTokens.darkAccent,
    textMuted: AppTokens.darkTextMuted,
    warning: AppTokens.darkWarning,
    danger: AppTokens.darkDanger,
  );

  @override
  AppColors copyWith({
    Color? accent,
    Color? textMuted,
    Color? warning,
    Color? danger,
  }) =>
      AppColors(
        accent: accent ?? this.accent,
        textMuted: textMuted ?? this.textMuted,
        warning: warning ?? this.warning,
        danger: danger ?? this.danger,
      );

  @override
  AppColors lerp(covariant AppColors? other, double t) {
    if (other == null) return this;
    return AppColors(
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      textMuted: Color.lerp(textMuted, other.textMuted, t) ?? textMuted,
      warning: Color.lerp(warning, other.warning, t) ?? warning,
      danger: Color.lerp(danger, other.danger, t) ?? danger,
    );
  }
}

class AppTheme {
  AppTheme._();

  static ThemeData light() => _build(
        brightness: Brightness.light,
        primary: AppTokens.lightPrimary,
        onPrimary: AppTokens.lightOnPrimary,
        background: AppTokens.lightBackground,
        surface: AppTokens.lightSurface,
        text: AppTokens.lightText,
        textMuted: AppTokens.lightTextMuted,
        error: AppTokens.lightDanger,
        ext: AppColors.light,
      );

  static ThemeData dark() => _build(
        brightness: Brightness.dark,
        primary: AppTokens.darkPrimary,
        onPrimary: AppTokens.darkOnPrimary,
        background: AppTokens.darkBackground,
        surface: AppTokens.darkSurface,
        text: AppTokens.darkText,
        textMuted: AppTokens.darkTextMuted,
        error: AppTokens.darkDanger,
        ext: AppColors.dark,
      );

  static ThemeData _build({
    required Brightness brightness,
    required Color primary,
    required Color onPrimary,
    required Color background,
    required Color surface,
    required Color text,
    required Color textMuted,
    required Color error,
    required AppColors ext,
  }) {
    final scheme = ColorScheme(
      brightness: brightness,
      primary: primary,
      onPrimary: onPrimary,
      secondary: ext.accent,
      onSecondary: onPrimary,
      error: error,
      onError: onPrimary,
      surface: surface,
      onSurface: text,
      surfaceContainerHighest: background,
      outline: textMuted.withValues(alpha: 0.35),
      outlineVariant: textMuted.withValues(alpha: 0.18),
    );

    final baseText = ThemeData(brightness: brightness, fontFamily: 'Inter').textTheme;
    final textTheme = baseText.copyWith(
      headlineMedium: baseText.headlineMedium?.copyWith(
        fontSize: 28,
        fontWeight: FontWeight.w600,
        color: text,
      ),
      titleLarge: baseText.titleLarge?.copyWith(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: text,
      ),
      titleMedium: baseText.titleMedium?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: text,
      ),
      bodyLarge: baseText.bodyLarge?.copyWith(
        fontSize: 16,
        color: text,
      ),
      bodyMedium: baseText.bodyMedium?.copyWith(
        fontSize: 14,
        color: text,
      ),
      bodySmall: baseText.bodySmall?.copyWith(
        fontSize: 14,
        color: textMuted,
      ),
      labelLarge: baseText.labelLarge?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      fontFamily: 'Inter',
      textTheme: textTheme,
      extensions: [ext],
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radius),
          side: BorderSide(color: textMuted.withValues(alpha: 0.18)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppTokens.s16,
          vertical: AppTokens.s12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radius),
          borderSide: BorderSide(color: textMuted.withValues(alpha: 0.3)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radius),
          borderSide: BorderSide(color: textMuted.withValues(alpha: 0.25)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTokens.radius),
          borderSide: BorderSide(color: primary, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(AppTokens.minTouchTarget, AppTokens.minTouchTarget),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radius),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(AppTokens.minTouchTarget, AppTokens.minTouchTarget),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radius),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(AppTokens.minTouchTarget, AppTokens.minTouchTarget),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radius),
        ),
      ),
    );
  }
}

extension AppThemeX on BuildContext {
  AppColors get appColors =>
      Theme.of(this).extension<AppColors>() ?? AppColors.light;
}
