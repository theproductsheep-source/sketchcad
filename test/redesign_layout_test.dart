import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sketchcad/app.dart';
import 'package:sketchcad/core/document.dart';
import 'package:sketchcad/core/geometry.dart';
import 'package:sketchcad/core/library.dart';
import 'package:sketchcad/core/settings.dart';
import 'package:sketchcad/core/units.dart';
import 'package:sketchcad/editor/cad_canvas.dart';
import 'package:sketchcad/editor/command_bar.dart';
import 'package:sketchcad/editor/editor_controller.dart';
import 'package:sketchcad/editor/ribbon.dart';

import 'app_fonts.dart';

/// Abre a tela inicial, com um desenho por modelo, numa tela de [size].
Future<void> openHome(WidgetTester tester, Size size, {String language = 'pt'}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final settings = SettingsController(prefs)..load();
  final library = LibraryController(prefs)..load();
  settings.setLanguage(language);
  for (final template in TemplateKind.values) {
    library.createDocument(
      name: 'desenho-${template.name}',
      template: template,
      unit: LengthUnit.mm,
      page: PageSize.unlimited,
    );
  }
  await tester.pumpWidget(SketchCadApp(settings: settings, library: library));
  await tester.pumpAndSettle();
}

Future<EditorController> openPlan(WidgetTester tester) async {
  final plan = find.text('desenho-plan');
  if (plan.evaluate().isEmpty) {
    await tester.dragUntilVisible(plan, find.byType(CustomScrollView), const Offset(0, -60));
  }
  await tester.ensureVisible(plan);
  await tester.pumpAndSettle();
  await tester.tap(plan);
  await tester.pumpAndSettle();
  return canvasOf(tester);
}

EditorController canvasOf(WidgetTester tester) =>
    tester.widget<CadCanvas>(find.byType(CadCanvas)).controller;

void main() {
  setUpAll(loadAppFonts);

  final desktop = TargetPlatformVariant.only(TargetPlatform.windows);

  // Um transbordo do layout vira exceção e derruba o teste sozinho.
  for (final language in ['pt', 'en', 'es']) {
    for (final size in const [
      Size(360, 640),
      Size(412, 915),
      Size(640, 360),
      Size(915, 412),
      Size(800, 1280),
      Size(1280, 800),
    ]) {
      testWidgets('toque, $language, $size: tudo cabe na tela', (tester) async {
        await openHome(tester, size, language: language);
        final controller = await openPlan(tester);
        for (final tool in Tool.values) {
          controller.setTool(tool);
          await tester.pumpAndSettle();
        }
        controller.setTool(Tool.select);
        controller.selectAll();
        await tester.pumpAndSettle();
        controller.select(controller.document.shapes.first.id);
        await tester.pumpAndSettle();
      });
    }

    testWidgets('computador, $language: tudo cabe na janela', (tester) async {
      await openHome(tester, const Size(1100, 700), language: language);
      final controller = await openPlan(tester);
      for (final tool in Tool.values) {
        controller.setTool(tool);
        await tester.pumpAndSettle();
      }
      controller.setTool(Tool.select);
      for (final shape in controller.document.shapes.toList()) {
        controller.select(shape.id);
        await tester.pumpAndSettle();
      }
    }, variant: desktop);
  }

  testWidgets('computador: a lista à esquerda troca o desenho aberto', (tester) async {
    await openHome(tester, const Size(1440, 900));
    final before = await openPlan(tester);
    expect(before.document.name, 'desenho-plan');
    await tester.tap(find.text('desenho-part'));
    await tester.pumpAndSettle();
    expect(canvasOf(tester).document.name, 'desenho-part');
  }, variant: desktop);

  testWidgets('computador: a linha de comando fica sempre visível e executa', (tester) async {
    await openHome(tester, const Size(1440, 900));
    final controller = await openPlan(tester);
    controller.openCommandBar();
    await tester.pumpAndSettle();
    final field = find.widgetWithText(TextField, 'Digite um comando (line, rect, offset 20...)');
    await tester.enterText(field, 'circle');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(controller.tool, Tool.circle);
  }, variant: desktop);

  testWidgets('computador: as opções da ferramenta ficam na faixa', (tester) async {
    await openHome(tester, const Size(1440, 900));
    final controller = await openPlan(tester);
    final ribbon = find.byType(Ribbon);
    final canvas = find.byType(CanvasOverlays);
    Finder inside(Finder area, Finder what) => find.descendant(of: area, matching: what);

    controller.setTool(Tool.dim);
    await tester.pumpAndSettle();
    await tester.tap(inside(ribbon, find.byTooltip('Raio')));
    await tester.pumpAndSettle();
    expect(controller.dimKind, DimKind.radius);
    expect(inside(canvas, find.byType(Text)), findsNothing);

    controller.setTool(Tool.offset);
    await tester.pumpAndSettle();
    await tester.enterText(inside(ribbon, find.byType(TextField)), '250');
    expect(controller.offsetDistanceMm, 250);

    controller.setTool(Tool.polyline);
    await tester.pumpAndSettle();
    expect(inside(ribbon, find.text('Concluir')), findsOneWidget);
    expect(inside(find.byType(CommandLine), find.text('Clique no ponto inicial:')), findsOneWidget);
  }, variant: desktop);

  for (final size in const [Size(1280, 800), Size(800, 1280)]) {
    testWidgets('tablet $size: as opções da ferramenta aparecem na faixa', (tester) async {
      await openHome(tester, size);
      final controller = await openPlan(tester);
      controller.setTool(Tool.polyline);
      await tester.pumpAndSettle();
      final button = find.text('Fechar').hitTestable();
      expect(find.descendant(of: find.byType(Ribbon), matching: button), findsOneWidget);
      expect(
        find.descendant(of: find.byType(CanvasOverlays), matching: find.byType(FilledButton)),
        findsNothing,
      );
      expect(find.text('Clique no ponto inicial'), findsOneWidget);
    });
  }

  for (final size in const [Size(1100, 700), Size(1280, 800), Size(800, 1280), Size(412, 915)]) {
    testWidgets('$size: a aba Modificar cabe e as ferramentas novas funcionam', (tester) async {
      await openHome(tester, size);
      final controller = await openPlan(tester);
      final tab = find.descendant(of: find.byType(Ribbon), matching: find.text('Modificar'));
      if (tab.evaluate().isEmpty) return; // o celular mostra as abas de outro jeito
      await tester.tap(tab.first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Girar').first);
      await tester.pumpAndSettle();
      expect(controller.tool, Tool.rotate);
      expect(controller.transformPicking, isTrue);
      expect(find.text('Manter original').evaluate().isNotEmpty ||
          find.byTooltip('Manter original').evaluate().isNotEmpty, isTrue);
      controller.select(controller.document.shapes.first.id);
      await tester.pumpAndSettle();
      controller.copySelection();
      await tester.pumpAndSettle();
    }, variant: desktop);
  }

  testWidgets('computador: um número digitado no mover abre a linha de comando com ele', (tester) async {
    await openHome(tester, const Size(1440, 900));
    final controller = await openPlan(tester);
    final shape = controller.document.shapes.first;
    controller.select(shape.id);
    controller.setTool(Tool.move);
    controller.clickAt(const Vec2(0, 0));
    controller.setCursor(const Vec2(10, 0));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.digit5);
    await tester.pumpAndSettle();
    expect(controller.commandBarOpen, isTrue);
    final field = find.descendant(of: find.byType(CommandLine), matching: find.byType(TextField));
    expect(tester.widget<TextField>(field).controller!.text, '5');
    await tester.enterText(field, '500');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(controller.tool, Tool.select);
    final moved = controller.shapeById(shape.id)!;
    expect(moved.bounds.x, closeTo(shape.bounds.x + 500, 1e-6));
  }, variant: desktop);

  testWidgets('novo desenho usa o nome digitado', (tester) async {
    await openHome(tester, const Size(1280, 800));
    await tester.tap(find.text('Novo desenho'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(of: find.byType(Dialog), matching: find.byType(TextField)),
      'casa-da-praia',
    );
    await tester.tap(find.text('Criar'));
    await tester.pumpAndSettle();
    expect(canvasOf(tester).document.name, 'casa-da-praia');
  });

  testWidgets('toque: as propriedades abrem pelo botão e mostram o objeto', (tester) async {
    await openHome(tester, const Size(412, 915));
    final controller = await openPlan(tester);
    controller.select(controller.document.shapes.first.id);
    await tester.pumpAndSettle();
    expect(find.text('Espessura'), findsNothing);
    await tester.tap(find.text('Propriedades'));
    await tester.pumpAndSettle();
    expect(find.text('Espessura'), findsOneWidget);
  });
}
