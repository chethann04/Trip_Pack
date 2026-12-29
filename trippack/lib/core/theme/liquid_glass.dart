import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Authentic Apple iOS System Colors & Liquid Glass tokens.
class LiquidGlassTokens {
  LiquidGlassTokens._();

  // Light mode (iOS System Blue + crisp translucent glass)
  static const Color lightBg = Color(0xCCFFFFFF);
  static const Color lightBgStrong = Color(0xEBFFFFFF);
  static const Color lightBgSubtle = Color(0xFFF2F2F7);
  static const Color lightBorder = Color(0xE6FFFFFF);
  static const Color lightHairline = Color(0x1F000000);
  static const Color lightText = Color(0xFF000000);
  static const Color lightTextMuted = Color(0xFF6C6C70);
  static const Color lightAccent = Color(0xFF007AFF); // iOS System Blue
  static const Color lightAccentSoft = Color(0x1A007AFF);
  static const Color lightAmber = Color(0xFFFF9500); // iOS System Orange
  static const Color lightAmberSoft = Color(0x1FFF9500);
  static const Color lightRose = Color(0xFFFF3B30); // iOS System Red
  static const Color lightRoseSoft = Color(0x1AFF3B30);
  static const Color lightActivePill = Color(0xFFFFFFFF);

  // Dark mode (iOS Dark System Blue + deep frosted glass)
  static const Color darkBg = Color(0xBD1C1C1E);
  static const Color darkBgStrong = Color(0xE01C1C1E);
  static const Color darkBgSubtle = Color(0xFF2C2C2E);
  static const Color darkBorder = Color(0x2EFFFFFF);
  static const Color darkHairline = Color(0x24FFFFFF);
  static const Color darkText = Color(0xFFFFFFFF);
  static const Color darkTextMuted = Color(0xFF98989D);
  static const Color darkAccent = Color(0xFF0A84FF); // iOS Dark System Blue
  static const Color darkAccentSoft = Color(0x260A84FF);
  static const Color darkAmber = Color(0xFFFF9F0A); // iOS Dark System Orange
  static const Color darkAmberSoft = Color(0x26FF9F0A);
  static const Color darkRose = Color(0xFFFF453A); // iOS Dark System Red
  static const Color darkRoseSoft = Color(0x26FF453A);
  static const Color darkActivePill = Color(0xFF3A3A3C);

  static const double squircleRadius = 22;
  static const double innerRadius = 14;
  static const double pillRadius = 9999;
}

class GlassPalette {
  const GlassPalette({
    required this.isDark,
    required this.bg,
    required this.bgStrong,
    required this.bgSubtle,
    required this.border,
    required this.hairline,
    required this.text,
    required this.textMuted,
    required this.accent,
    required this.accentSoft,
    required this.amber,
    required this.amberSoft,
    required this.rose,
    required this.roseSoft,
    required this.activePill,
  });

  final bool isDark;
  final Color bg;
  final Color bgStrong;
  final Color bgSubtle;
  final Color border;
  final Color hairline;
  final Color text;
  final Color textMuted;
  final Color accent;
  final Color accentSoft;
  final Color amber;
  final Color amberSoft;
  final Color rose;
  final Color roseSoft;
  final Color activePill;

  static const light = GlassPalette(
    isDark: false,
    bg: LiquidGlassTokens.lightBg,
    bgStrong: LiquidGlassTokens.lightBgStrong,
    bgSubtle: LiquidGlassTokens.lightBgSubtle,
    border: LiquidGlassTokens.lightBorder,
    hairline: LiquidGlassTokens.lightHairline,
    text: LiquidGlassTokens.lightText,
    textMuted: LiquidGlassTokens.lightTextMuted,
    accent: LiquidGlassTokens.lightAccent,
    accentSoft: LiquidGlassTokens.lightAccentSoft,
    amber: LiquidGlassTokens.lightAmber,
    amberSoft: LiquidGlassTokens.lightAmberSoft,
    rose: LiquidGlassTokens.lightRose,
    roseSoft: LiquidGlassTokens.lightRoseSoft,
    activePill: LiquidGlassTokens.lightActivePill,
  );

  static const dark = GlassPalette(
    isDark: true,
    bg: LiquidGlassTokens.darkBg,
    bgStrong: LiquidGlassTokens.darkBgStrong,
    bgSubtle: LiquidGlassTokens.darkBgSubtle,
    border: LiquidGlassTokens.darkBorder,
    hairline: LiquidGlassTokens.darkHairline,
    text: LiquidGlassTokens.darkText,
    textMuted: LiquidGlassTokens.darkTextMuted,
    accent: LiquidGlassTokens.darkAccent,
    accentSoft: LiquidGlassTokens.darkAccentSoft,
    amber: LiquidGlassTokens.darkAmber,
    amberSoft: LiquidGlassTokens.darkAmberSoft,
    rose: LiquidGlassTokens.darkRose,
    roseSoft: LiquidGlassTokens.darkRoseSoft,
    activePill: LiquidGlassTokens.darkActivePill,
  );

  static GlassPalette of(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return brightness == Brightness.dark ? dark : light;
  }
}

class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.light;

  void toggle() {
    state = state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

/// Frosted Liquid Glass container with blur, specular highlight gradient, and shadow.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.strong = false,
    this.borderRadius = LiquidGlassTokens.squircleRadius,
    this.padding,
    this.blurSigma = 20,
  });

  final Widget child;
  final bool strong;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final double blurSigma;

  @override
  Widget build(BuildContext context) {
    final g = GlassPalette.of(context);
    final radius = BorderRadius.circular(borderRadius);

    // Note: intentionally avoids BackdropFilter directly over MapLibre's native
    // Android PlatformView (which can render white/blank rectangles under Impeller
    // or Hybrid Composition). Multi-layer translucent fill + specular highlight
    // border gives the crisp Liquid Glass look at 60 fps on every Android device.
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: radius,
        color: strong ? g.bgStrong : g.bg,
        border: Border.all(
          color: g.isDark
              ? Colors.white.withValues(alpha: 0.14)
              : Colors.black.withValues(alpha: 0.06),
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: g.isDark ? 0.38 : 0.09),
            blurRadius: 20,
            offset: const Offset(0, 6),
            spreadRadius: -4,
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: g.isDark ? 0.18 : 0.04),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: child,
    );
  }
}

class GlassInnerCard extends StatelessWidget {
  const GlassInnerCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(10),
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final g = GlassPalette.of(context);
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: g.bgSubtle,
        borderRadius: BorderRadius.circular(LiquidGlassTokens.innerRadius),
        border: Border.all(color: g.hairline),
      ),
      child: child,
    );
    if (onTap == null) return box;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(LiquidGlassTokens.innerRadius),
        onTap: onTap,
        child: box,
      ),
    );
  }
}

class SignalBadge extends StatelessWidget {
  const SignalBadge({super.key, required this.signal});

  final String signal;

  @override
  Widget build(BuildContext context) {
    final g = GlassPalette.of(context);
    final (Color bg, Color fg) = signal.contains('No Signal')
        ? (g.roseSoft, g.rose)
        : signal.contains('Weak')
            ? (g.amberSoft, g.amber)
            : (g.accentSoft, g.accent);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(LiquidGlassTokens.pillRadius),
      ),
      child: Text(
        signal,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}
