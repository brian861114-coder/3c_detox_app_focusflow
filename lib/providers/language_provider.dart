import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/app_strings.dart';

class LanguageProvider with ChangeNotifier {
  static const _prefsKey = 'language_code';

  String _currentLanguage = 'en';

  LanguageProvider() {
    _load();
  }

  String get currentLanguage => _currentLanguage;

  Locale get locale => switch (_currentLanguage) {
        'zh' => const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant', countryCode: 'TW'),
        final code => Locale(code),
      };

  /// Reads everything again, after a backup was restored.
  Future<void> reload() => _load();

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefsKey);
    _currentLanguage = appStrings.containsKey(saved) ? saved! : systemLanguageCode();
    notifyListeners();
  }

  Future<void> changeLanguage(String code) async {
    if (!appStrings.containsKey(code)) return;
    _currentLanguage = code;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, code);
  }

  String translate(String key, {Map<String, String> arguments = const {}}) {
    var value = appStrings[_currentLanguage]?[key] ?? key;
    arguments.forEach((name, text) => value = value.replaceAll('{$name}', text));
    return value;
  }
}
