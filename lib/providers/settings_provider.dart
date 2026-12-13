// lib/providers/settings_provider.dart
import 'package:material_ui/material_ui.dart';

import '../services/local_store.dart';

class SettingsProvider extends ChangeNotifier {
  SettingsProvider() {
    final box = LocalStore.settings;
    _themeMode = ThemeMode.values.firstWhere(
      (m) => m.name == box.get('themeMode'),
      orElse: () => ThemeMode.light,
    );
    _languageCode = (box.get('language') as String?) ?? 'en';
  }

  late ThemeMode _themeMode;
  late String _languageCode;

  ThemeMode get themeMode => _themeMode;
  String get languageCode => _languageCode;
  bool get isArabic => _languageCode == 'ar';
  Locale get locale => Locale(_languageCode);

  void setThemeMode(ThemeMode mode) {
    _themeMode = mode;
    LocalStore.settings.put('themeMode', mode.name);
    notifyListeners();
  }

  void setLanguage(String code) {
    _languageCode = code;
    LocalStore.settings.put('language', code);
    notifyListeners();
  }
}
