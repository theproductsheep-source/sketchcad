import 'dart:math' as math;

import 'package:intl/intl.dart';

/// Unidades de exibição. Internamente tudo é guardado em milímetros;
/// a unidade só altera como os valores são mostrados e digitados.
enum LengthUnit {
  mm,
  cm,
  m;

  String get symbol => name;

  /// Casas decimais mostradas para cada unidade.
  int get decimals => switch (this) {
        LengthUnit.mm => 0,
        LengthUnit.cm => 1,
        LengthUnit.m => 2,
      };

  double fromMm(double mm) => switch (this) {
        LengthUnit.mm => mm,
        LengthUnit.cm => mm / 10,
        LengthUnit.m => mm / 1000,
      };

  double toMm(double value) => switch (this) {
        LengthUnit.mm => value,
        LengthUnit.cm => value * 10,
        LengthUnit.m => value * 1000,
      };

  /// Número formatado segundo o idioma (vírgula em pt/es, ponto em en).
  String formatNumber(double mm, String locale) {
    var value = fromMm(mm);
    final epsilon = 0.5 / math.pow(10, decimals);
    if (value.abs() < epsilon) value = 0; // evita "-0,0"
    return NumberFormat.decimalPatternDigits(
      locale: locale,
      decimalDigits: decimals,
    ).format(value);
  }

  /// Número com o símbolo da unidade, por exemplo "190,0 cm".
  String format(double mm, String locale) => '${formatNumber(mm, locale)} $symbol';

  /// Converte um texto digitado nesta unidade para milímetros.
  double? parse(String text, String locale) {
    try {
      final number = NumberFormat.decimalPattern(locale).parse(text.trim());
      return toMm(number.toDouble());
    } on FormatException {
      return null;
    }
  }

  static LengthUnit fromName(String? name) => LengthUnit.values.firstWhere(
        (u) => u.name == name,
        orElse: () => LengthUnit.cm,
      );
}
