import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sketchcad/ui/sk_icons.dart';

void main() {
  test('todo SkIcon tem um SVG que segue a cor do ícone', () {
    for (final icon in SkIcon.values) {
      final file = File(icon.asset);
      expect(file.existsSync(), isTrue, reason: icon.asset);
      final svg = file.readAsStringSync();
      expect(svg, contains('viewBox="0 0 24 24"'), reason: icon.asset);
      expect(svg, contains('currentColor'), reason: icon.asset);
    }
  });

  test('os nomes dos arquivos são únicos', () {
    final files = SkIcon.values.map((i) => i.file).toSet();
    expect(files.length, SkIcon.values.length);
  });
}
