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

  /// Número para campos de edição: sem separador de milhar, com
  /// [extraDecimals] casas a mais que a exibição normal.
  String formatPlain(double mm, String locale, {int extraDecimals = 1}) {
    var value = fromMm(mm);
    final digits = decimals + extraDecimals;
    final epsilon = 0.5 / math.pow(10, digits);
    if (value.abs() < epsilon) value = 0;
    final format = NumberFormat.decimalPatternDigits(locale: locale, decimalDigits: digits);
    format.turnOffGrouping();
    return format.format(value);
  }

  /// Tira os zeros à direita da vírgula: "2500,0" vira "2500".
  static String trimZeros(String text) =>
      text.contains(RegExp(r'[.,]')) ? text.replaceFirst(RegExp(r'[.,]?0+$'), '') : text;

  /// Converte um texto digitado nesta unidade para milímetros.
  double? parse(String text, String locale) {
    final value = parseNumber(text);
    return value == null ? null : toMm(value);
  }

  /// Lê um número digitado com vírgula ou ponto decimal. Quando aparecem os
  /// dois, o último é o decimal ("1.234,5" e "1,234.5" valem 1234,5).
  static double? parseNumber(String text) {
    var t = text.trim().replaceAll(RegExp(r'\s'), '');
    if (t.isEmpty) return null;
    final comma = t.lastIndexOf(',');
    final dot = t.lastIndexOf('.');
    if (comma >= 0 && dot >= 0) {
      t = comma > dot ? t.replaceAll('.', '').replaceAll(',', '.') : t.replaceAll(',', '');
    } else if (comma >= 0) {
      t = t.replaceAll(',', '.');
    }
    final value = double.tryParse(t);
    if (value == null || value.isNaN || value.isInfinite) return null;
    return value;
  }

  static LengthUnit fromName(String? name) => LengthUnit.values.firstWhere(
        (u) => u.name == name,
        orElse: () => LengthUnit.cm,
      );
}
