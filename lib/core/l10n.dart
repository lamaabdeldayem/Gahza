// lib/core/l10n.dart
//
// Lightweight English/Arabic support (bonus): context.tr('Bookings', 'الحجوزات').
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../providers/settings_provider.dart';

extension L10nX on BuildContext {
  /// True when the app is in Arabic. Reads the app's locale (MaterialApp gets
  /// it from SettingsProvider), so it rebuilds when the language changes and
  /// is safe anywhere, including inside ListView itemBuilders (where
  /// context.select is not allowed).
  bool get isAr => Localizations.localeOf(this).languageCode == 'ar';

  /// Picks the right language and rebuilds when it changes.
  String tr(String en, String ar) => isAr ? ar : en;

  /// Same, for callbacks (does not listen).
  String trRead(String en, String ar) =>
      read<SettingsProvider>().isArabic ? ar : en;
}
