import 'package:flutter/gestures.dart';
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
import 'package:sketchcad/editor/layers.dart';
import 'package:sketchcad/editor/properties.dart';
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
    // O primeiro campo é o da distância; o outro, a espessura do estilo.
    await tester.enterText(inside(ribbon, find.byType(TextField)).first, '250');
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

  testWidgets('computador: linha por cliques, Enter termina, e arrastar também desenha',
      (tester) async {
    await openHome(tester, const Size(1440, 900));
    final controller = await openPlan(tester);
    controller
      ..snapGrid = false
      ..toggleSnapPoints();
    expect(controller.snapPointsOn, isFalse);
    final center = tester.getCenter(find.byType(CadCanvas));
    final before = controller.document.shapes.length;
    int added() => controller.document.shapes.length - before;
    const mouse = PointerDeviceKind.mouse;

    controller.setTool(Tool.line);
    await tester.pumpAndSettle();
    await tester.tapAt(center, kind: mouse);
    // Um clique com a mão tremida (4 px) conta como clique.
    final shaky = await tester.startGesture(center + const Offset(100, 0), kind: mouse);
    await shaky.moveBy(const Offset(2, 0));
    await shaky.moveBy(const Offset(2, 0));
    await shaky.up();
    await tester.tapAt(center + const Offset(100, 100), kind: mouse);
    await tester.pumpAndSettle();
    expect(added(), 2);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(controller.hasPending, isFalse);
    expect(controller.commandBarOpen, isFalse);

    // O tremido também vale para o primeiro ponto.
    final first = await tester.startGesture(center, kind: mouse);
    await first.moveBy(const Offset(2, 0));
    await first.moveBy(const Offset(2, 0));
    await first.up();
    await tester.pumpAndSettle();
    expect(added(), 2);
    expect(controller.pendingPoints.length, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(controller.hasPending, isFalse);
    expect(controller.tool, Tool.line);

    for (final (i, tool) in const [Tool.line, Tool.rect, Tool.circle].indexed) {
      controller.setTool(tool);
      await tester.pumpAndSettle();
      await tester.dragFrom(center, const Offset(80, 60), kind: mouse);
      await tester.pumpAndSettle();
      expect(added(), 3 + i);
      expect(controller.hasPending, isFalse);
    }
  }, variant: desktop);

  testWidgets('tablet: retângulo por toques, com zoom de dois dedos no meio', (tester) async {
    await openHome(tester, const Size(1280, 800));
    final controller = await openPlan(tester);
    controller.setTool(Tool.rect);
    await tester.pumpAndSettle();
    expect(find.text('Clique no primeiro canto'), findsOneWidget);
    final center = tester.getCenter(find.byType(CadCanvas));
    final before = controller.document.shapes.length;
    await tester.tapAt(center);
    await tester.pumpAndSettle();
    expect(find.text('Clique no canto oposto'), findsOneWidget);

    final a = await tester.startGesture(center - const Offset(40, 0), pointer: 11);
    final b = await tester.startGesture(center + const Offset(40, 0), pointer: 12);
    await a.moveBy(const Offset(-60, 0));
    await b.moveBy(const Offset(60, 0));
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    expect(controller.pendingPoints.length, 1);
    expect(controller.document.shapes.length, before);

    await tester.tapAt(center + const Offset(150, 120));
    await tester.pumpAndSettle();
    expect(controller.document.shapes.length, before + 1);
    expect(controller.document.shapes.last, isA<RectShape>());
  });

  // Nos tamanhos de referência, as opções de todas as ferramentas aparecem sem
  // rolar a faixa, e a camada e o estilo ficam sempre à direita.
  for (final (size, platform) in const [
    (Size(1440, 900), TargetPlatform.windows),
    (Size(1280, 720), TargetPlatform.windows),
    (Size(1100, 700), TargetPlatform.windows),
    (Size(1280, 800), TargetPlatform.android),
    (Size(800, 1280), TargetPlatform.android),
  ]) {
    testWidgets('faixa $size: opções, camada e estilo à vista', (tester) async {
      await openHome(tester, size);
      final controller = await openPlan(tester);
      final ribbon = find.byType(Ribbon);
      for (final modify in [false, true]) {
        if (modify) {
          await tester.tap(find.text('Modificar'));
          await tester.pumpAndSettle();
        }
        for (final tool in Tool.values) {
          if (tool.isTransform && !modify) continue;
          controller.setTool(tool);
          await tester.pumpAndSettle();
          final scroll = tester.state<ScrollableState>(
            find.descendant(of: ribbon, matching: find.byType(Scrollable)).first,
          );
          expect(scroll.position.maxScrollExtent, 0, reason: '$size $tool modify=$modify');
          expect(find.descendant(of: ribbon, matching: find.byType(LayerSelect)), findsOneWidget);
          expect(
            find.descendant(
              of: ribbon,
              matching: find.byWidgetPredicate((w) => w is StyleColorDots || w is StyleButton),
            ),
            findsOneWidget,
          );
        }
      }
    }, variant: TargetPlatformVariant.only(platform));
  }

  testWidgets('computador: o estilo escolhido vale para a próxima linha', (tester) async {
    await openHome(tester, const Size(1440, 900));
    final controller = await openPlan(tester);
    controller.setTool(Tool.line);
    await tester.pumpAndSettle();
    final ribbon = find.byType(Ribbon);
    expect(find.descendant(of: ribbon, matching: find.text('Estilo do próximo objeto')),
        findsOneWidget);
    await tester.enterText(
      find.descendant(of: find.byType(StyleWidthField), matching: find.byType(TextField)),
      '3',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.tap(find.byType(StyleDashSelect));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tracejado').last);
    await tester.pumpAndSettle();
    controller
      ..startDraw(const Vec2(0, 0))
      ..updateDraw(const Vec2(2000, 1000))
      ..endDraw();
    await tester.pumpAndSettle();
    expect(controller.document.shapes.last.style,
        const ShapeStyle(width: 3, dash: LineDash.dashed));
  }, variant: desktop);

  testWidgets('tablet em pé: Pincel pelo botão Mais e o traço pelo botão Estilo', (tester) async {
    await openHome(tester, const Size(800, 1280));
    final controller = await openPlan(tester);
    await tester.tap(find.byTooltip('Mais ferramentas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pincel'));
    await tester.pumpAndSettle();
    expect(controller.tool, Tool.brush);

    await tester.tap(find.byType(StyleButton));
    await tester.pumpAndSettle();
    expect(find.text('Estilo do próximo objeto'), findsOneWidget);
    await tester.tap(find.text('Pontilhado'));
    await tester.pumpAndSettle();
    expect(controller.nextStyle.dash, LineDash.dotted);
    // Um toque fora fecha.
    await tester.tapAt(const Offset(200, 900));
    await tester.pumpAndSettle();
    expect(find.text('Pontilhado'), findsNothing);
    expect(controller.tool, Tool.brush);
  });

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
