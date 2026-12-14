import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sketchcad/core/document.dart';
import 'package:sketchcad/core/geometry.dart';
import 'package:sketchcad/core/perspective.dart';
import 'package:sketchcad/core/units.dart';
import 'package:sketchcad/editor/editor_controller.dart';

PerspectiveGrid grid2() => const PerspectiveGrid(
      horizonY: 100,
      vpLeft: -2000,
      vpRight: 2000,
      cornerX: 0,
      top: -300,
      bottom: 400,
    );

EditorController newController() {
  SharedPreferences.setMockInitialValues({});
  return EditorController(SketchDocument(id: 'a', name: 'x', unit: LengthUnit.mm));
}

void main() {
  group('PerspectiveGrid', () {
    test('as linhas de fuga passam pelos pontos de fuga', () {
      final g = grid2();
      final lines = g.lines().where((l) => l.plane == PerspectivePlane.left);
      expect(lines, isNotEmpty);
      // Toda linha horizontal da parede esquerda aponta para VL.
      for (final l in lines) {
        if (l.a.x == g.cornerX && l.b.x != l.a.x) {
          final toVp = g.vl - l.a;
          final dir = l.b - l.a;
          final cross = toVp.x * dir.y - toVp.y * dir.x;
          expect(cross.abs() / (toVp.length * dir.length), lessThan(1e-9));
        }
      }
    });

    test('os degraus de profundidade crescem até o alcance e ficam mais juntos', () {
      final tt = grid2().depthSteps;
      expect(tt.first, 0);
      expect(tt.last, closeTo(PerspectiveGrid.reach, 1e-9));
      final steps = [for (var i = 1; i < tt.length; i++) tt[i] - tt[i - 1]];
      for (var i = 1; i < steps.length; i++) {
        expect(steps[i], lessThan(steps[i - 1]));
      }
    });

    test('ocultar tira linhas e nós', () {
      final g = grid2().copyWith(visible: false);
      expect(g.lines(), isEmpty);
      expect(g.nodes(), isEmpty);
    });

    test('1 ponto tem linhas e nós', () {
      final g = grid2().copyWith(mode: PerspectiveMode.onePoint, width: 800);
      expect(g.lines(), isNotEmpty);
      expect(g.nodes(), isNotEmpty);
    });

    test('json ida e volta', () {
      final g = grid2().copyWith(density: 12, showFloor: false, lockDirections: true);
      final back = PerspectiveGrid.fromJson(g.toJson());
      expect(back.density, 12);
      expect(back.showFloor, isFalse);
      expect(back.lockDirections, isTrue);
      expect(back.vpLeft, -2000);
      expect(back.mode, PerspectiveMode.twoPoint);
    });

    test('travar numa direção de fuga projeta o ponto', () {
      final g = grid2();
      const from = Vec2(0, 100);
      // Quase na direção do ponto de fuga direito (horizontal).
      final locked = g.lockTo(from, const Vec2(500, 110));
      expect(locked.y, closeTo(100, 1e-9));
      // Longe de qualquer direção: não muda.
      final free = g.lockTo(from, const Vec2(300, 300), maxDegrees: 5);
      expect(free, const Vec2(300, 300));
    });

    test('alças movem a grade', () {
      final g = grid2().moveHandle(PerspectiveHandle.horizon, const Vec2(0, 50));
      expect(g.horizonY, 50);
      final g2 = g.moveHandle(PerspectiveHandle.vpRight, const Vec2(3000, 999));
      expect(g2.vpRight, 3000);
      expect(g2.horizonY, 50);
    });
  });

  group('documento e editor', () {
    test('a grade vai e volta no JSON do desenho', () {
      final doc = SketchDocument(id: 'a', name: 'x', unit: LengthUnit.mm, perspective: grid2());
      final back = SketchDocument.fromJson(doc.cloneAs('b').toJson());
      expect(back.perspective, isNotNull);
      expect(back.perspective!.density, 8);
    });

    test('a ferramenta Perspectiva cria a grade e o desfazer a remove', () {
      final c = newController();
      expect(c.perspective, isNull);
      c.setTool(Tool.perspective);
      expect(c.perspective, isNotNull);
      c.undo();
      expect(c.perspective, isNull);
      c.redo();
      expect(c.perspective, isNotNull);
    });

    test('arrastar uma alça é um único passo de histórico', () {
      final c = newController()..setTool(Tool.perspective);
      final before = c.perspective!;
      c.beginPerspectiveDrag(PerspectiveHandle.horizon);
      c.dragPerspective(const Vec2(0, 10));
      c.dragPerspective(const Vec2(0, 20));
      c.endPerspectiveDrag();
      expect(c.perspective!.horizonY, 20);
      c.undo();
      expect(c.perspective!.horizonY, before.horizonY);
    });

    test('capturar nós da grade', () {
      final c = newController();
      c.document.perspective = grid2();
      c.snapGrid = false;
      final node = grid2().nodes().first;
      final p = c.snapPoint(node + const Vec2(1, 1));
      expect(p.distanceTo(node), lessThan(2));
      expect(c.snapKind, isNotNull);
    });
  });

  group('pincel', () {
    test('um traço vira um objeto à mão livre', () {
      final c = newController()..setTool(Tool.brush);
      c.scale = 1;
      c.brushStart(const Vec2(0, 0));
      for (var i = 1; i <= 30; i++) {
        c.brushMove(Vec2(i * 5.0, math.sin(i / 3) * 10));
      }
      c.brushEnd();
      expect(c.document.shapes.length, 1);
      final s = c.document.shapes.single as FreehandShape;
      expect(s.points.first, const Vec2(0, 0));
      expect(s.points.length, greaterThan(2));
      expect(s.style.width, c.brushWidthPx);
      c.undo();
      expect(c.document.shapes, isEmpty);
    });

    test('um toque vira um ponto e cancelar não grava', () {
      final c = newController()..setTool(Tool.brush);
      c.brushStart(const Vec2(5, 5));
      c.brushEnd();
      expect((c.document.shapes.single as FreehandShape).points.length, 1);
      c.brushStart(const Vec2(0, 0));
      c.brushMove(const Vec2(100, 100));
      c.brushCancel();
      expect(c.document.shapes.length, 1);
      expect(c.draft, isNull);
    });

    test('pressão só é guardada quando a caneta informa', () {
      final c = newController()..setTool(Tool.brush);
      c.scale = 1;
      c.brushStart(const Vec2(0, 0), pressure: 0.2);
      c.brushMove(const Vec2(10, 0), pressure: 0.8);
      c.brushMove(const Vec2(20, 10), pressure: 0.5);
      c.brushEnd();
      expect((c.document.shapes.single as FreehandShape).pressures, isNotNull);
      c.setBrushSmoothing(0);
      c.brushStart(const Vec2(0, 0));
      c.brushMove(const Vec2(10, 0));
      c.brushEnd();
      expect((c.document.shapes.last as FreehandShape).pressures, isNull);
    });
  });
}
