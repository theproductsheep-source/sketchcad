import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sketchcad/app.dart';
import 'package:sketchcad/core/geometry.dart';
import 'package:sketchcad/core/shortcuts.dart';
import 'package:sketchcad/editor/cad_canvas.dart';
import 'package:sketchcad/editor/editor_controller.dart';
import 'package:sketchcad/editor/ribbon.dart';

import 'app_fonts.dart';
import 'redesign_layout_test.dart' show openHome, openPlan;

/// Passa o cursor sobre [target] e espera a dica abrir.
Future<void> hover(WidgetTester tester, TestGesture mouse, Finder target) async {
  await mouse.moveTo(Offset.zero);
  await tester.pumpAndSettle();
  await mouse.moveTo(tester.getCenter(target));
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

Finder inRibbon(String name) =>
    find.descendant(of: find.byType(Ribbon), matching: find.byTooltip(name));

/// Botão da faixa cuja dica é só o nome, sem tecla.
Finder onlyName(String name) => find.descendant(
      of: find.byType(Ribbon),
      matching: find.byWidgetPredicate((w) => w is Tooltip && w.message == name),
    );

void main() {
  setUpAll(loadAppFonts);

  final desktop = TargetPlatformVariant.only(TargetPlatform.windows);

  Future<TestGesture> addMouse(WidgetTester tester) async {
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    return mouse;
  }

  testWidgets('computador: a dica mostra o nome e a tecla', (tester) async {
    await openHome(tester, const Size(1440, 900));
    await openPlan(tester);
    final mouse = await addMouse(tester);

    await hover(tester, mouse, inRibbon('Linha'));
    expect(find.text('L'), findsOneWidget);

    await hover(tester, mouse, find.text('Ortogonal'));
    expect(find.text('F8'), findsOneWidget);

    await tester.tap(find.text('Modificar'));
    await tester.pumpAndSettle();
    await hover(tester, mouse, inRibbon('Girar'));
    expect(find.text('Shift + R'), findsOneWidget);

    // Desligado, por falta de seleção, o botão também ensina a tecla.
    await hover(tester, mouse, inRibbon('Duplicar'));
    expect(find.text('Ctrl + D'), findsOneWidget);
  }, variant: desktop);

  testWidgets('computador: a dica segue o atalho trocado', (tester) async {
    await openHome(tester, const Size(1440, 900));
    await openPlan(tester);
    final mouse = await addMouse(tester);
    final shortcuts =
        AppScope.of(tester.element(find.byType(CadCanvas))).settings.shortcuts;

    shortcuts.remove(AppAction.toolLine, const KeyCombo(LogicalKeyboardKey.keyL));
    await tester.pumpAndSettle();
    expect(onlyName('Linha'), findsOneWidget);

    shortcuts.add(AppAction.toolLine, const KeyCombo(LogicalKeyboardKey.keyK, alt: true));
    await tester.pumpAndSettle();
    await hover(tester, mouse, inRibbon('Linha'));
    expect(find.text('Alt + K'), findsOneWidget);
  }, variant: desktop);

  testWidgets('tablet: a dica mostra só o nome', (tester) async {
    await openHome(tester, const Size(1280, 800));
    await openPlan(tester);
    expect(onlyName('Linha'), findsOneWidget);
  });

  testWidgets('computador: os atalhos de cota, captura e exibição funcionam', (tester) async {
    await openHome(tester, const Size(1440, 900));
    final c = await openPlan(tester);

    Future<void> press(LogicalKeyboardKey key, [LogicalKeyboardKey? modifier]) async {
      if (modifier != null) await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyEvent(key);
      if (modifier != null) await tester.sendKeyUpEvent(modifier);
      await tester.pumpAndSettle();
    }

    const alt = LogicalKeyboardKey.altLeft;
    const ctrl = LogicalKeyboardKey.controlLeft;
    const shift = LogicalKeyboardKey.shiftLeft;
    const digits = [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit5,
      LogicalKeyboardKey.digit6,
    ];
    for (final (i, digit) in digits.indexed) {
      await press(digit, alt);
      expect(c.tool, Tool.dim);
      expect(c.dimKind, DimKind.values[i]);
    }

    final toggles = <(bool Function(), LogicalKeyboardKey, LogicalKeyboardKey?)>[
      (() => c.snapEndpoint, LogicalKeyboardKey.keyE, alt),
      (() => c.snapMidpoint, LogicalKeyboardKey.keyM, alt),
      (() => c.snapCenter, LogicalKeyboardKey.keyC, alt),
      (() => c.snapIntersection, LogicalKeyboardKey.keyI, alt),
      (() => c.snapPointsOn, LogicalKeyboardKey.f3, null),
      (() => c.showGrid, LogicalKeyboardKey.f7, null),
      (() => c.perspective?.visible ?? false, LogicalKeyboardKey.keyP, alt),
      (() => c.showLeftPanel, LogicalKeyboardKey.digit1, ctrl),
      (() => c.showRightPanel, LogicalKeyboardKey.digit2, ctrl),
    ];
    for (final (value, key, modifier) in toggles) {
      final before = value();
      await press(key, modifier);
      expect(value(), !before, reason: key.keyLabel);
      await press(key, modifier);
      expect(value(), before, reason: key.keyLabel);
    }

    c.setTool(Tool.select);
    c.addShape(const PolylineShape(
      id: 'poli',
      layer: 0,
      points: [Vec2(0, 0), Vec2(1000, 0), Vec2(1000, 500)],
    ));
    int vertices() => (c.selected! as PolylineShape).vertexCount;
    await press(LogicalKeyboardKey.keyI);
    expect(vertices(), 4);
    await press(LogicalKeyboardKey.keyI, shift);
    expect(vertices(), 3);

    await press(LogicalKeyboardKey.keyS, shift);
    expect(find.byType(Dialog), findsOneWidget);
  }, variant: desktop);
}
