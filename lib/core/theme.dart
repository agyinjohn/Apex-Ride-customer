import 'package:flutter/material.dart';

/// Apex Ride brand. Almost everything is ink, white and soft grey; the orange accent is kept
/// for what the passenger should act on: the main button, the selected option and links.
class Brand {
  static const accent = Color(0xFFEA580C);
  static const ink = Color(0xFF111827);
  static const offer = Color(0xFF4F46E5);
  static const success = Color(0xFF16A34A);
  static const danger = Color(0xFFDC2626);
}

/// Corner radii used across the app.
class Radii {
  static const tile = 16.0;
  static const card = 24.0;
  static const sheet = 28.0;
}

/// Type scale. Big, heavy headings and small grey secondary text do most of the work.
class AppText {
  static const display = TextStyle(fontSize: 32, fontWeight: FontWeight.w800, height: 1.1, letterSpacing: -0.6);
  static const headline = TextStyle(fontSize: 26, fontWeight: FontWeight.w800, height: 1.15, letterSpacing: -0.4);
  static const section = TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.2);
  static const title = TextStyle(fontSize: 17, fontWeight: FontWeight.w600);
  static const price = TextStyle(fontSize: 18, fontWeight: FontWeight.w700);
}

bool isDark(BuildContext context) => Theme.of(context).brightness == Brightness.dark;

/// Soft grey used for tiles, chips, inputs and secondary buttons.
Color surfaceMuted(BuildContext context) => isDark(context) ? const Color(0xFF1E2530) : const Color(0xFFF0F2F4);

/// Page colour behind cards on screens built from stacked sections.
Color surfaceSunken(BuildContext context) => isDark(context) ? const Color(0xFF05080D) : const Color(0xFFF0F2F4);

/// Card and sheet colour.
Color surfaceCard(BuildContext context) => isDark(context) ? const Color(0xFF111722) : Colors.white;

/// Secondary text.
Color textMuted(BuildContext context) => isDark(context) ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);

Color inkOrWhite(BuildContext context) => isDark(context) ? Colors.white : Brand.ink;

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final bg = dark ? const Color(0xFF0B0F17) : Colors.white;
  final fg = dark ? Colors.white : Brand.ink;
  final muted = dark ? const Color(0xFF1E2530) : const Color(0xFFF0F2F4);
  final scheme = ColorScheme.fromSeed(seedColor: Brand.accent, brightness: brightness).copyWith(
    primary: Brand.accent,
    onPrimary: Colors.white,
    surface: bg,
    onSurface: fg,
    secondaryContainer: muted,
    onSecondaryContainer: fg,
    surfaceContainerHighest: muted,
  );
  final pill = RoundedRectangleBorder(borderRadius: BorderRadius.circular(32));

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
    splashFactory: InkSparkle.splashFactory,
    dividerTheme: DividerThemeData(color: muted, thickness: 1, space: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      surfaceTintColor: Colors.transparent,
      foregroundColor: fg,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      centerTitle: true,
      titleTextStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: fg),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 58),
        shape: pill,
        textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        padding: const EdgeInsets.symmetric(horizontal: 22),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 58),
        shape: pill,
        foregroundColor: fg,
        backgroundColor: muted,
        side: BorderSide.none,
        textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Brand.accent,
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: muted,
      selectedColor: Brand.accent.withValues(alpha: 0.14),
      side: BorderSide.none,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      labelStyle: TextStyle(fontSize: 16, color: fg),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      showCheckmark: false,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: fg,
      titleTextStyle: TextStyle(fontSize: 17, color: fg),
      subtitleTextStyle: TextStyle(fontSize: 15, color: dark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: dark ? const Color(0xFF111722) : Colors.white,
      surfaceTintColor: Colors.transparent,
      showDragHandle: false,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: dark ? const Color(0xFF111722) : Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.card)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? Colors.white : Brand.ink,
      contentTextStyle: TextStyle(color: dark ? Brand.ink : Colors.white, fontSize: 15),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: Brand.accent),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: muted,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.tile), borderSide: BorderSide.none),
      hintStyle: TextStyle(color: dark ? const Color(0xFF6B7280) : const Color(0xFF9CA3AF)),
    ),
  );
}
