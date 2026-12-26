import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sketchcad/ui/adaptive.dart';

void main() {
  test('a interface muda com o tamanho da tela e o sistema', () {
    FormFactor of(double w, double h, TargetPlatform p) => formFactorOf(Size(w, h), p);

    expect(of(1440, 900, TargetPlatform.windows), FormFactor.desktop);
    expect(of(1280, 800, TargetPlatform.linux), FormFactor.desktop);
    expect(of(900, 700, TargetPlatform.windows), FormFactor.tablet);
    expect(of(1280, 560, TargetPlatform.windows), FormFactor.desktop);
    expect(of(1280, 800, TargetPlatform.android), FormFactor.tablet);
    expect(of(800, 1280, TargetPlatform.android), FormFactor.tablet);
    expect(of(412, 915, TargetPlatform.android), FormFactor.phonePortrait);
    expect(of(915, 412, TargetPlatform.android), FormFactor.phoneLandscape);
  });

  test('controles de toque têm pelo menos 44 px', () {
    for (final format in FormFactor.values) {
      final m = UiMetrics.forFormat(format);
      final sides = [m.control, m.button, m.toolButton, m.menuItem];
      expect(sides.every((s) => s >= (format.touch ? 44 : 28)), isTrue, reason: '$format');
    }
  });
}
