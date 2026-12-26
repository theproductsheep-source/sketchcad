import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sketchcad/app.dart';
import 'package:sketchcad/core/document.dart';
import 'package:sketchcad/core/library.dart';
import 'package:sketchcad/core/settings.dart';
import 'package:sketchcad/core/units.dart';
import 'package:sketchcad/editor/cad_canvas.dart';
import 'package:sketchcad/editor/editor_controller.dart';

import 'app_fonts.dart';

/// Abre o editor com a planta de exemplo numa tela de [size] e devolve o
/// controlador.
Future<EditorController> openEditor(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final settings = SettingsController(prefs)..load();
  final library = LibraryController(prefs)..load();
  settings.setLanguage('pt');
  library.createDocument(
    name: 'planta-sala',
    template: TemplateKind.plan,
    unit: LengthUnit.mm,
    page: PageSize.unlimited,
  );
  await tester.pumpWidget(SketchCadApp(settings: settings, library: library));
  await tester.pumpAndSettle();
  await tester.tap(find.text('planta-sala'));
  await tester.pumpAndSettle();
  return tester.widget<CadCanvas>(find.byType(CadCanvas)).controller;
}

IconButton buttonOf(WidgetTester tester, String tooltip) => tester.widget<IconButton>(
  find.descendant(of: find.byTooltip(tooltip), matching: find.byType(IconButton)),
);

void main() {
  setUpAll(loadAppFonts);

  const sizes = {
    'celular estreito': Size(360, 780),
    'celular': Size(412, 915),
    'celular deitado': Size(915, 412),
    'tablet': Size(1280, 800),
  };

  for (final MapEntry(key: name, value: size) in sizes.entries) {
    testWidgets('$name: a lixeira exclui a seleção e o desfazer a traz de volta', (tester) async {
      final controller = await openEditor(tester, size);
      final total = controller.document.shapes.length;
      expect(total, greaterThan(0));
      expect(tester.takeException(), isNull);

      controller.clearSelection();
      await tester.pumpAndSettle();
      expect(buttonOf(tester, 'Excluir seleção').onPressed, isNull);

      controller.select(controller.document.shapes.first.id);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Excluir seleção'));
      await tester.pumpAndSettle();
      expect(controller.document.shapes, hasLength(total - 1));
      expect(buttonOf(tester, 'Excluir seleção').onPressed, isNull);

      await tester.tap(find.byTooltip('Desfazer'));
      await tester.pumpAndSettle();
      expect(controller.document.shapes, hasLength(total));
    });
  }

  for (final size in const [Size(412, 915), Size(1280, 800)]) {
    testWidgets('no toque ($size), Configurações fica no menu Arquivo', (tester) async {
      await openEditor(tester, size);
      expect(find.byTooltip('Configurações'), findsNothing);

      await tester.tap(find.byTooltip('Arquivo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Configurações'));
      await tester.pumpAndSettle();
      expect(find.text('Idioma'), findsOneWidget);
    });
  }

  testWidgets('no computador, Configurações fica na barra', (tester) async {
    await openEditor(tester, const Size(1280, 800));
    expect(find.byTooltip('Configurações'), findsOneWidget);

    await tester.tap(find.text('Arquivo'));
    await tester.pumpAndSettle();
    expect(find.text('Salvar'), findsOneWidget);
    expect(find.text('Configurações'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}
