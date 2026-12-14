import 'package:flutter_test/flutter_test.dart';
import 'package:sketchcad/ui/adaptive.dart';

void main() {
  test('ícones e botões acompanham a largura da janela', () {
    final phone = UiMetrics.forWidth(400);
    final desktop = UiMetrics.forWidth(1360);
    final large = UiMetrics.forWidth(2200);
    expect(desktop.toolIcon, 20);
    expect(desktop.toolIcon, lessThan(phone.toolIcon));
    expect(large.toolButton, greaterThan(desktop.toolButton));
    // O ícone sempre cabe no botão, com folga.
    for (final m in [phone, desktop, large]) {
      expect(m.toolIcon, lessThan(m.toolButton));
    }
  });
}
