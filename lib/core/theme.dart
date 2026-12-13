// lib/core/theme.dart
//
// Zaffa look: deep rose + warm gold on cream (light) / plum night (dark).
import 'package:material_ui/material_ui.dart';

class ZColors {
  static const rose = Color(0xFFB5446E);
  static const roseDark = Color(0xFF8C2F55);
  static const gold = Color(0xFFC9A227);
  static const cream = Color(0xFFFFF8F3);
  static const blush = Color(0xFFF7E1E8);
  static const ink = Color(0xFF2B1B24);
  static const plum = Color(0xFF1C1219);
  static const plumSurface = Color(0xFF2A1C25);
  static const success = Color(0xFF2E8B57);
  static const warning = Color(0xFFE08A1E);
  static const danger = Color(0xFFD64545);
}

class ZTheme {
  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness b) {
    final dark = b == Brightness.dark;
    final scheme = ColorScheme.fromSeed(seedColor: ZColors.rose, brightness: b)
        .copyWith(
      primary: dark ? const Color(0xFFE38AAA) : ZColors.rose,
      secondary: ZColors.gold,
      surface: dark ? ZColors.plumSurface : Colors.white,
      error: ZColors.danger,
    );
    final radius = BorderRadius.circular(16);
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: dark ? ZColors.plum : ZColors.cream,
      appBarTheme: AppBarTheme(
        backgroundColor: dark ? ZColors.plum : ZColors.cream,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: dark ? Colors.white : ZColors.ink,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: dark ? const Color(0xFF3B2A35) : const Color(0xFFF0DCE3)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? const Color(0xFF241820) : Colors.white,
        border: OutlineInputBorder(borderRadius: radius),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: dark ? const Color(0xFF3B2A35) : const Color(0xFFEBD3DC)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 50),
          shape: RoundedRectangleBorder(borderRadius: radius),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 50),
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    );
  }
}
