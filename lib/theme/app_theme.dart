// App theme v3 — Logo F identity.
//
// Palette (locked 2026-12-04, Jeetu chose Logo F):
//   Primary red #EF1C1A — the logo's red background. Marks the primary
//   action, the active toggle, progress and the streak.
//   Secondary orange #FF7A00 -> #FFB300 — gradient for the big primary
//   button / + button only, matching the approved UI v2 previews.
//   Dark background #0B0B0F, dark surface #15151C. No purple/blue.
//   No emoji in chrome — Material icons only.
//   Radii: 12dp cards, 16dp sheets/buttons, 8dp chips. 8pt spacing.
//   Type: Material 3 type scale, system Roboto, tabular figures for times.
//   One dominant element per screen (next-alarm time, ringing count).
import 'package:flutter/material.dart';

class AppTheme {
  AppTheme._();

  /// Logo F red.
  static const Color brandRed = Color(0xFFEF1C1A);
  static const Color brandRedDark = Color(0xFFC41412);
  /// Orange secondary, used only as the second stop of the primary gradient.
  static const Color brandOrange = Color(0xFFFF7A00);
  static const Color brandAmber = Color(0xFFFFB300);

  /// Red -> orange gradient for the big primary button / + button.
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [brandOrange, brandRed],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
  static const LinearGradient primaryGradientVertical = LinearGradient(
    colors: [brandAmber, brandOrange, brandRed],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  // Dark scheme — the primary (only) design in v3. Alarm apps live at night.
  static const Color darkBackground = Color(0xFF0B0B0F);
  static const Color darkSurface = Color(0xFF15151C);
  static const Color darkSurfaceVariant = Color(0xFF1E1E27);
  static const Color darkOutline = Color(0xFF2A2A35);
  static const Color darkOnSurface = Color(0xFFF5F5F2);
  static const Color darkSecondary = Color(0xFF9A9AA5);
  static const Color darkTertiary = Color(0xFF6B6B76);

  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      primary: brandRed,
      onPrimary: Color(0xFFFFFFFF),
      secondary: brandOrange,
      onSecondary: Color(0xFFFFFFFF),
      surface: darkSurface,
      onSurface: darkOnSurface,
      surfaceContainerLow: darkSurfaceVariant,
      surfaceContainerHighest: darkSurfaceVariant,
      outline: darkOutline,
      error: Color(0xFFFF6B5E),
    );
    return _build(scheme, darkBackground, darkSecondary, darkTertiary);
  }

  // Kept for compatibility; v3 forces dark mode (themeMode: ThemeMode.dark).
  static ThemeData light() => dark();

  static ThemeData _build(ColorScheme scheme, Color background,
      Color secondary, Color tertiary) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      brightness: Brightness.dark,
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
            states.contains(WidgetState.selected)
                ? const Color(0xFFFFFFFF)
                : null),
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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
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

/// Big primary button with the red->orange gradient (UI v2 Save / Start).
class GradientButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  const GradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: AppTheme.primaryGradient,
          borderRadius: BorderRadius.circular(16),
        ),
        child: ElevatedButton(
          onPressed: onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            textStyle:
                const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 22),
                const SizedBox(width: 8),
              ],
              Text(label),
            ],
          ),
        ),
      ),
    );
  }
}
