import 'package:flutter_test/flutter_test.dart';
import 'package:sketchcad/core/units.dart';

void main() {
  group('LengthUnit', () {
    test('converte de e para milímetros', () {
      expect(LengthUnit.mm.fromMm(1900), 1900);
      expect(LengthUnit.cm.fromMm(1900), 190);
      expect(LengthUnit.m.fromMm(1900), 1.9);
      expect(LengthUnit.cm.toMm(190), 1900);
      expect(LengthUnit.m.toMm(1.9), 1900);
    });

    test('formata conforme a unidade e o idioma', () {
      expect(LengthUnit.cm.format(1900, 'pt'), '190,0 cm');
      expect(LengthUnit.cm.format(1900, 'en'), '190.0 cm');
      expect(LengthUnit.m.format(1900, 'es'), '1,90 m');
      expect(LengthUnit.mm.format(1900, 'pt'), '1.900 mm');
    });

    test('não mostra zero negativo', () {
      expect(LengthUnit.cm.format(-0.001, 'pt'), '0,0 cm');
    });

    test('interpreta o texto digitado', () {
      expect(LengthUnit.cm.parse('190,5', 'pt'), closeTo(1905, 1e-9));
      expect(LengthUnit.m.parse('1.5', 'en'), closeTo(1500, 1e-9));
      expect(LengthUnit.cm.parse('abc', 'pt'), isNull);
    });

    test('aceita vírgula ou ponto decimal ao digitar', () {
      expect(LengthUnit.parseNumber('6,59'), closeTo(6.59, 1e-9));
      expect(LengthUnit.parseNumber('6.59'), closeTo(6.59, 1e-9));
      expect(LengthUnit.parseNumber('1.234,5'), closeTo(1234.5, 1e-9));
      expect(LengthUnit.parseNumber('1,234.5'), closeTo(1234.5, 1e-9));
      expect(LengthUnit.parseNumber(' -12 '), -12);
      expect(LengthUnit.parseNumber(''), isNull);
      expect(LengthUnit.parseNumber('1,2,3x'), isNull);
    });

    test('campo de edição: sem milhar e com uma casa a mais', () {
      expect(LengthUnit.mm.formatPlain(1900, 'pt'), '1900,0');
      expect(LengthUnit.cm.formatPlain(1905, 'en'), '190.50');
      expect(LengthUnit.m.formatPlain(1900, 'es'), '1,900');
      expect(LengthUnit.m.formatPlain(-0.0001, 'pt'), '0,000');
    });

    test('fromName cai em cm para valores desconhecidos', () {
      expect(LengthUnit.fromName('m'), LengthUnit.m);
      expect(LengthUnit.fromName('xyz'), LengthUnit.cm);
      expect(LengthUnit.fromName(null), LengthUnit.cm);
    });
  });
}
