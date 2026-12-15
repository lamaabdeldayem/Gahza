// lib/core/l10n.dart
//
// Lightweight English/Arabic support (bonus): context.tr('Bookings', 'الحجوزات').
import 'package:flutter/material.dart' show TimeOfDay;
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../providers/settings_provider.dart';

extension L10nX on BuildContext {
  /// True when the app is in Arabic. Reads the app's locale (MaterialApp gets
  /// it from SettingsProvider), so it rebuilds when the language changes and
  /// is safe anywhere, including inside ListView itemBuilders (where
  /// context.select is not allowed).
  bool get isAr => Localizations.localeOf(this).languageCode == 'ar';

  /// Picks the right language and rebuilds when it changes.
  String tr(String en, String ar) => isAr ? arabicDigits(ar) : en;

  /// Same, for callbacks (does not listen).
  String trRead(String en, String ar) =>
      read<SettingsProvider>().isArabic ? arabicDigits(ar) : en;
}

/// True while the app is in Arabic. Set by the app root (Intl.defaultLocale),
/// so helpers without a BuildContext (prices, dates) can follow it.
bool get appIsArabic => (Intl.defaultLocale ?? '').startsWith('ar');

const _arabicDigits = '٠١٢٣٤٥٦٧٨٩';
final _decimalMark = RegExp(r'(?<=\d)([.,])(?=\d)');

final _number = RegExp(r'(?<![A-Za-z@_\d])\d[\d.,]*(?<=\d)(?![A-Za-z@_\d])');

/// "3,500.5" -> "٣٬٥٠٠٫٥". Numbers touching Latin letters ("nada37@…",
/// "Studio 2B") are left alone. Only for text shown on screen, never for
/// text that gets parsed or saved.
String arabicDigits(String s) {
  if (!s.contains(RegExp(r'\d'))) return s;
  return s.replaceAllMapped(_number, (m) {
    final marked = m[0]!.replaceAllMapped(_decimalMark, (d) => d[1] == '.' ? '٫' : '٬');
    return String.fromCharCodes(
        marked.codeUnits.map((c) => c >= 0x30 && c <= 0x39 ? _arabicDigits.codeUnitAt(c - 0x30) : c));
  });
}

/// Arabic numerals when the app is in Arabic, otherwise unchanged.
String localDigits(Object s) => appIsArabic ? arabicDigits('$s') : '$s';

extension LocalTimeOfDay on TimeOfDay {
  /// format(context) with Arabic numerals when the app is in Arabic.
  String formatL(BuildContext context) => localDigits(format(context));
}

extension LocalDateFormat on DateFormat {
  /// format() with Arabic numerals when the app is in Arabic.
  String formatL(DateTime d) => localDigits(format(d));
}
