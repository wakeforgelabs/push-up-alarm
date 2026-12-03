// App theme — one deliberate identity, not a default.
//
// Design dials (see UI_NOTES.md):
//   Variance HIGH — one dominant element per screen (the next-alarm time,
//   the ringing count). Everything else recedes.
//   Motion LOW — no blanket fades. Only progress, switch, and tap feedback move.
//   Density — home is a dense list like Google Clock / Alarmy; ringing is sparse.
//
// Palette: dark-first, near-black, ONE accent.
//   Amber #FFB300 is the morning / wake-up colour (Alarmy's yellow identity
//   family, our own shade). It marks only the primary action, the active
//   toggle, progress, and the streak flame. It never appears as a gradient
//   and never fills a whole card.
//   No purple/blue gradient anywhere. No emoji in chrome — Material icons only.
//   Radii: 12dp cards, 16dp sheets, 8dp chips. Spacing on an 8pt grid.
//   Type: Material 3 type scale, system Roboto, tabular figures for times.
import 'package:flutter/material.dart';

class AppTheme {
  AppTheme._();

  static const Color amber = Color(0xFFFFB300);
  static const Color amberDark = Color(0xFFE69F00);

  // Dark scheme — the primary design. Alarm apps live at night.
  static const Color darkBackground = Color(0xFF0B0B0F);
  static const Color darkSurface = Color(0xFF15151C);
  static const Color darkSurfaceVariant = Color(0xFF1E1E27);
  static const Color darkOutline = Color(0xFF2A2A35);
  static const Color darkOnSurface = Color(0xFFF5F5F2);
  static const Color darkSecondary = Color(0xFF9A9AA5);
  static const Color darkTertiary = Color(0xFF6B6B76);

  // Light scheme — same amber, warm paper background, not cream-orange.
  static const Color lightBackground = Color(0xFFF7F6F3);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceVariant = Color(0xFFEFEDE8);
  static const Color lightOutline = Color(0xFFDDD9D1);
  static const Color lightOnSurface = Color(0xFF14141A);
  static const Color lightSecondary = Color(0xFF5A5A63);
  static const Color lightTertiary = Color(0xFF8A8A92);

  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      primary: amber,
      onPrimary: Color(0xFF1A1200),
      secondary: amber,
      onSecondary: Color(0xFF1A1200),
      surface: darkSurface,
      onSurface: darkOnSurface,
      surfaceContainerLow: darkSurfaceVariant,
      surfaceContainerHighest: darkSurfaceVariant,
      outline: darkOutline,
      error: Color(0xFFFF6B5E),
    );
    return _build(scheme, darkBackground, darkSecondary, darkTertiary, true);
  }

  static ThemeData light() {
    const scheme = ColorScheme.light(
      primary: amberDark,
      onPrimary: Color(0xFFFFFFFF),
      secondary: amberDark,
      onSecondary: Color(0xFFFFFFFF),
      surface: lightSurface,
      onSurface: lightOnSurface,
      surfaceContainerLow: lightSurfaceVariant,
      surfaceContainerHighest: lightSurfaceVariant,
      outline: lightOutline,
      error: Color(0xFFB3261E),
    );
    return _build(scheme, lightBackground, lightSecondary, lightTertiary, false);
  }

  static ThemeData _build(ColorScheme scheme, Color background,
      Color secondary, Color tertiary, bool isDark) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      brightness: isDark ? Brightness.dark : Brightness.light,
      // Material 3 type scale. Times use tabular figures so digits
      // never shift width when the clock ticks.
      textTheme: TextTheme(
        displayLarge: TextStyle(
          fontSize: 57,
          fontWeight: FontWeight.w700,
          letterSpacing: -1.5,
          color: scheme.onSurface,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        displayMedium: TextStyle(
          fontSize: 45,
          fontWeight: FontWeight.w700,
          letterSpacing: -1,
          color: scheme.onSurface,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        headlineLarge: TextStyle(
          fontSize: 32,
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        titleLarge: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
        ),
        bodyLarge: TextStyle(fontSize: 16, color: scheme.onSurface),
        bodyMedium: TextStyle(fontSize: 14, color: scheme.onSurface),
        bodySmall: TextStyle(fontSize: 12, color: secondary),
        labelLarge: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
        ),
        labelMedium: TextStyle(fontSize: 12, color: secondary),
      ),
      appBarTheme: AppBarThemeData(
        backgroundColor: background,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: scheme.outline.withOpacity(0.6)),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? scheme.onPrimary : null),
        trackColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.outline),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: background,
        indicatorColor: scheme.primary.withOpacity(0.18),
        labelTextStyle: WidgetStateProperty.all(
          const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          minimumSize: const Size.fromHeight(56),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        side: BorderSide(color: scheme.outline),
      ),
    );
  }
}
