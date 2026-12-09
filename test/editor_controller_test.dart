import 'dart:ui' show Offset;

import 'package:flutter_test/flutter_test.dart';
import 'package:sketchcad/core/document.dart';
import 'package:sketchcad/core/geometry.dart';
import 'package:sketchcad/core/units.dart';
import 'package:sketchcad/editor/editor_controller.dart';

EditorController makeController() {
  final doc = SketchDocument(id: 'd', name: 't', unit: LengthUnit.cm);
  return EditorController(doc)
    ..scale = 0.1
    ..snapGrid = false
    ..snapEndpoint = false;
}

void main() {
  group('desenho', () {
    test('desenhar uma linha cria o objeto e permite desfazer e refazer', () {
      final c = makeController()..setTool(Tool.line);
      c.startDraw(const Vec2(0, 0));
      c.updateDraw(const Vec2(1000, 0));
      c.endDraw();

      expect(c.document.shapes.length, 1);
      expect(c.document.shapes.first, isA<LineShape>());
      expect(c.selectedId, c.document.shapes.first.id);

      c.undo();
      expect(c.document.shapes, isEmpty);
      expect(c.canRedo, isTrue);

      c.redo();
      expect(c.document.shapes.length, 1);
    });

    test('um toque sem arrastar não cria objeto', () {
      final c = makeController()..setTool(Tool.rect);
      c.startDraw(const Vec2(10, 10));
      c.endDraw();
      expect(c.document.shapes, isEmpty);
      expect(c.canUndo, isFalse);
    });

    test('retângulo e círculo usam a camada ativa', () {
      final c = makeController()..activeLayer = 2;
      c.setTool(Tool.rect);
      c.startDraw(const Vec2(0, 0));
      c.updateDraw(const Vec2(500, 300));
      c.endDraw();
      c.setTool(Tool.circle);
      c.startDraw(const Vec2(2000, 2000));
      c.updateDraw(const Vec2(2400, 2000));
      c.endDraw();

      expect(c.document.shapes.length, 2);
      expect(c.document.shapes.every((s) => s.layer == 2), isTrue);
      expect((c.document.shapes[1] as CircleShape).radius, closeTo(400, 1e-9));
    });

    test('excluir a seleção entra no histórico', () {
      final c = makeController()..setTool(Tool.line);
      c.startDraw(const Vec2(0, 0));
      c.updateDraw(const Vec2(1000, 0));
      c.endDraw();
      c.deleteSelected();
      expect(c.document.shapes, isEmpty);
      c.undo();
      expect(c.document.shapes.length, 1);
    });
  });

  group('captura', () {
    test('grade: passo redondo conforme o zoom', () {
      final c = makeController();
      expect(c.gridStepMm, 200); // 12 px a 0,1 px/mm = 120 mm -> próximo passo 200
      c.scale = 1;
      expect(c.gridStepMm, 20); // 12 mm -> 20
    });

    test('grade: arredonda para o passo', () {
      final c = makeController()..snapGrid = true;
      expect(c.snapPoint(const Vec2(130, 290)), const Vec2(200, 200));
    });

    test('ponto final: gruda no canto mais próximo e informa o indicador', () {
      final c = makeController()..snapEndpoint = true;
      c.document.shapes = const [
        RectShape(id: 'r', layer: 0, origin: Vec2(0, 0), width: 1000, height: 500),
      ];
      final p = c.snapPoint(const Vec2(1010, 8));
      expect(p, const Vec2(1000, 0));
      expect(c.snapHit, const Vec2(1000, 0));
    });

    test('ortogonal: trava no eixo dominante', () {
      final c = makeController()..ortho = true;
      expect(c.snapPoint(const Vec2(500, 40), from: Vec2.zero), const Vec2(500, 0));
      expect(c.snapPoint(const Vec2(30, 700), from: Vec2.zero), const Vec2(0, 700));
    });
  });

  group('seleção e movimento', () {
    test('arrastar um objeto gera um único passo de desfazer', () {
      final c = makeController();
      c.document.shapes = const [
        RectShape(id: 'r', layer: 0, origin: Vec2(0, 0), width: 100, height: 100),
      ];
      c.select('r');
      c.beginMove();
      c.moveSelected(const Vec2(10, 0));
      c.moveSelected(const Vec2(10, 5));
      c.endMove();

      expect((c.document.shapes.first as RectShape).origin, const Vec2(20, 5));
      c.undo();
      expect((c.document.shapes.first as RectShape).origin, const Vec2(0, 0));
      expect(c.canUndo, isFalse);
    });

    test('hitAt acha o objeto no contorno', () {
      final c = makeController();
      c.document.shapes = const [
        RectShape(id: 'r', layer: 0, origin: Vec2(0, 0), width: 1000, height: 1000),
      ];
      expect(c.hitAt(const Vec2(500, 20))?.id, 'r');
      expect(c.hitAt(const Vec2(500, 500)), isNull);
    });

    test('ocultar a camada remove a seleção', () {
      final c = makeController();
      c.document.shapes = const [
        RectShape(id: 'r', layer: 1, origin: Vec2(0, 0), width: 10, height: 10),
      ];
      c.select('r');
      c.setLayerVisible(1, false);
      expect(c.selectedId, isNull);
    });
  });

  group('vista', () {
    test('zoom mantém fixo o ponto sob o cursor', () {
      final c = makeController()
        ..offset = Offset.zero
        ..scale = 1;
      const focal = Offset(100, 60);
      final before = c.toWorld(focal);
      c.zoomAt(focal, 2);
      final after = c.toWorld(focal);
      expect(c.scale, 2);
      expect(after.x, closeTo(before.x, 1e-9));
      expect(after.y, closeTo(before.y, 1e-9));
    });

    test('o zoom respeita os limites', () {
      final c = makeController();
      c.zoomAt(Offset.zero, 1e9);
      expect(c.scale, EditorController.maxScale);
      c.zoomAt(Offset.zero, 1e-12);
      expect(c.scale, EditorController.minScale);
    });
  });
}
