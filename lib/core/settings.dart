import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'units.dart';

/// Idiomas disponíveis e seus nomes (sempre escritos no próprio idioma).
const supportedLanguages = <String, String>{
  'pt': 'Português (Brasil)',
  'en': 'English',
  'es': 'Español',
};

/// Preferências do app: idioma, tema e unidade padrão dos novos desenhos.
class SettingsController extends ChangeNotifier {
  SettingsController(this._prefs);

  final SharedPreferences _prefs;

  static const _kLocale = 'settings.locale';
  static const _kTheme = 'settings.theme';
  static const _kUnit = 'settings.unit';

  Locale _locale = const Locale('pt');
  ThemeMode _themeMode = ThemeMode.system;
  LengthUnit _defaultUnit = LengthUnit.cm;

  Locale get locale => _locale;
  ThemeMode get themeMode => _themeMode;
  LengthUnit get defaultUnit => _defaultUnit;

  /// Tag usada para formatar números e datas (por exemplo "pt").
  String get localeTag => _locale.toLanguageTag();

  void load() {
    final saved = _prefs.getString(_kLocale);
    final device = PlatformDispatcher.instance.locale.languageCode;
    final code = supportedLanguages.containsKey(saved)
        ? saved!
        : (supportedLanguages.containsKey(device) ? device : 'pt');
    _locale = Locale(code);
    _themeMode = ThemeMode.values.firstWhere(
      (m) => m.name == _prefs.getString(_kTheme),
      orElse: () => ThemeMode.system,
    );
    _defaultUnit = LengthUnit.fromName(_prefs.getString(_kUnit));
  }

  void setLanguage(String code) {
    if (!supportedLanguages.containsKey(code) || code == _locale.languageCode) return;
    _locale = Locale(code);
    _prefs.setString(_kLocale, code);
    notifyListeners();
  }

  void setThemeMode(ThemeMode mode) {
    if (mode == _themeMode) return;
    _themeMode = mode;
    _prefs.setString(_kTheme, mode.name);
    notifyListeners();
  }

  void setDefaultUnit(LengthUnit unit) {
    if (unit == _defaultUnit) return;
    _defaultUnit = unit;
    _prefs.setString(_kUnit, unit.name);
    notifyListeners();
  }
}
