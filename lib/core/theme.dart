// lib/core/theme.dart
//
// Gahza design system — the same tokens as the "Gahza – App Design" canvas:
// aubergine + rosewood on porcelain, Instrument Serif for headlines and
// Manrope for the interface.
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class ZColors {
  // Brand
  static const aubergine = Color(0xFF3B1D3F); // brand, dark cards
  static const night = Color(0xFF1A0F1C); // photo overlays, dark mode
  static const rosewood = Color(0xFFB24A68); // main actions
  static const rosewoodDark = Color(0xFF8E3450); // labels on blush
  static const blush = Color(0xFFF6E7EA); // AI, highlights, selected
  static const blushText = Color(0xFF5A2840); // text on blush
  static const pinkLight = Color(0xFFF2C6D2); // accents on dark
  static const champagne = Color(0xFFEAD9C6); // warm accents

  // Neutrals
  static const porcelain = Color(0xFFFAF6F3); // app background
  static const ink = Color(0xFF221A24); // text
  static const muted = Color(0xFF6E6470); // secondary text
  static const line = Color(0xFFECE3E3); // borders
  static const lineStrong = Color(0xFFD9C6CC); // outlined buttons

  // Status
  static const success = Color(0xFF1F5A3C);
  static const successBg = Color(0xFFE7F2EC);
  static const warning = Color(0xFFE08A1E);
  static const danger = Color(0xFFB3261E);
  static const star = Color(0xFFE0A526);

  // Old names, kept so code written with the previous theme still compiles.
  static const rose = rosewood;
  static const roseDark = rosewoodDark;
  static const gold = champagne;
  static const cream = porcelain;
  static const plum = night;
  static const plumSurface = Color(0xFF2A1A2D);
}

/// Headline fonts. Use these for big titles, artist names and prices.
class ZType {
  static TextStyle display({
    double size = 30,
    Color? color,
    bool italic = false,
  }) => GoogleFonts.getFont(
    'Instrument Serif',
    fontSize: size,
    height: 1.05,
    fontWeight: FontWeight.w400,
    fontStyle: italic ? FontStyle.italic : FontStyle.normal,
    color: color,
  );

  /// For the Arabic wordmark "جاهزة".
  static TextStyle arabic({double size = 20, Color? color}) =>
      GoogleFonts.getFont('Amiri', fontSize: size, height: 1.1, color: color);

  static TextStyle ui({
    double size = 14,
    FontWeight weight = FontWeight.w500,
    Color? color,
  }) => GoogleFonts.getFont(
    'Manrope',
    fontSize: size,
    fontWeight: weight,
    color: color,
  );
}

class ZTheme {
  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  /// Puts Manrope on every text style, keeping each style's size and weight.
  /// (Done style by style: in Flutter 3.47+ google_fonts' getTextTheme uses
  /// the new material_ui TextTheme, which doesn't mix with material.dart.)
  static TextTheme _manrope(TextTheme t) {
    TextStyle? m(TextStyle? s) =>
        s == null ? null : GoogleFonts.getFont('Manrope', textStyle: s);
    return t.copyWith(
      displayLarge: m(t.displayLarge),
      displayMedium: m(t.displayMedium),
      displaySmall: m(t.displaySmall),
      headlineLarge: m(t.headlineLarge),
      headlineMedium: m(t.headlineMedium),
      headlineSmall: m(t.headlineSmall),
      titleLarge: m(t.titleLarge),
      titleMedium: m(t.titleMedium),
      titleSmall: m(t.titleSmall),
      bodyLarge: m(t.bodyLarge),
      bodyMedium: m(t.bodyMedium),
      bodySmall: m(t.bodySmall),
      labelLarge: m(t.labelLarge),
      labelMedium: m(t.labelMedium),
      labelSmall: m(t.labelSmall),
    );
  }

  static ThemeData _build(Brightness b) {
    final dark = b == Brightness.dark;
    final bg = dark ? ZColors.night : ZColors.porcelain;
    final surface = dark ? ZColors.plumSurface : Colors.white;
    final onBg = dark ? Colors.white : ZColors.ink;
    final muted = dark ? const Color(0xFFCDBFCB) : ZColors.muted;
    final line = dark ? const Color(0xFF3E2A42) : ZColors.line;
    final primary = dark ? const Color(0xFFE38AA6) : ZColors.rosewood;
    final onPrimary = dark ? ZColors.night : Colors.white;
    final radius = BorderRadius.circular(16);

    final scheme =
        ColorScheme.fromSeed(
          seedColor: ZColors.rosewood,
          brightness: b,
        ).copyWith(
          primary: primary,
          onPrimary: onPrimary,
          secondary: dark ? ZColors.champagne : ZColors.aubergine,
          onSecondary: dark ? ZColors.night : Colors.white,
          surface: surface,
          onSurface: onBg,
          onSurfaceVariant: muted,
          outline: dark ? line : ZColors.lineStrong,
          outlineVariant: line,
          error: ZColors.danger,
        );

    final base = ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: scheme,
    );
    final text = _manrope(
      base.textTheme,
    ).apply(bodyColor: onBg, displayColor: onBg);
    final buttonText = ZType.ui(size: 16, weight: FontWeight.w700);

    return base.copyWith(
      scaffoldBackgroundColor: bg,
      textTheme: text,
      hintColor: muted,
      dividerColor: line,
      dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        foregroundColor: onBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: ZType.display(size: 28, color: onBg),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: line),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 18,
        ),
        hintStyle: TextStyle(color: muted),
        labelStyle: TextStyle(color: muted),
        prefixIconColor: muted,
        suffixIconColor: muted,
        border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: primary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: const BorderSide(color: ZColors.danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: const BorderSide(color: ZColors.danger, width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: onPrimary,
          minimumSize: const Size(64, 56),
          shape: RoundedRectangleBorder(borderRadius: radius),
          textStyle: buttonText,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: onBg,
          backgroundColor: surface,
          minimumSize: const Size(64, 56),
          side: BorderSide(color: dark ? line : ZColors.lineStrong),
          shape: RoundedRectangleBorder(borderRadius: radius),
          textStyle: buttonText,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          textStyle: ZType.ui(size: 14, weight: FontWeight.w700),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: primary,
        side: BorderSide(color: line),
        shape: const StadiumBorder(),
        showCheckmark: false,
        labelStyle: ZType.ui(size: 13, weight: FontWeight.w600, color: onBg),
        secondaryLabelStyle: ZType.ui(
          size: 13,
          weight: FontWeight.w600,
          color: onPrimary,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: dark ? const Color(0xFF4A2A47) : ZColors.blush,
        height: 72,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return ZType.ui(
            size: 11,
            weight: selected ? FontWeight.w700 : FontWeight.w600,
            color: selected ? primary : muted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(color: selected ? primary : muted);
        }),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: primary),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? ZColors.plumSurface : ZColors.ink,
        contentTextStyle: ZType.ui(size: 14, color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}
