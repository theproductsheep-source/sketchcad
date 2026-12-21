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
    ..snapEndpoint = false
    ..snapMidpoint = false
    ..snapCenter = false
    ..snapIntersection = false;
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

    test('hitAt prefere a linha à cota que encosta nela', () {
      final c = makeController();
      c.document.shapes = const [
        LineShape(id: 'l', layer: 0, a: Vec2(0, 0), b: Vec2(0, 2000)),
        DimensionShape(
          id: 'd',
          layer: 0,
          dimKind: DimKind.vertical,
          p1: Vec2(0, 0),
          p2: Vec2(0, 2000),
          place: Vec2(-800, 1000),
        ),
      ];
      // Na extremidade da linha, onde começa a linha de chamada da cota.
      expect(c.hitAt(const Vec2(0, 0))?.id, 'l');
      expect(c.hitAt(const Vec2(0, 2000))?.id, 'l');
      // Só a cota: linha de chamada longe da linha medida e o texto.
      expect(c.hitAt(const Vec2(-400, 0))?.id, 'd');
      expect(c.hitAt(const Vec2(-800, 1000))?.id, 'd');
    });

    test('arrastar a extremidade da linha não mexe na cota', () {
      final c = makeController();
      const dim = DimensionShape(
        id: 'd',
        layer: 0,
        dimKind: DimKind.vertical,
        p1: Vec2(0, 0),
        p2: Vec2(0, 2000),
        place: Vec2(-800, 1000),
      );
      c.document.shapes = const [
        LineShape(id: 'l', layer: 0, a: Vec2(0, 0), b: Vec2(0, 2000)),
        dim,
      ];
      c.snapGrid = false;
      c.select(c.hitAt(const Vec2(0, 2000))!.id);
      final handle = c.handleAt(const Vec2(0, 2000))!;
      c.beginHandleDrag(handle);
      c.dragHandle(const Vec2(0, 3000));
      c.endMove();
      expect((c.shapeById('l') as LineShape).b, const Vec2(0, 3000));
      final d = c.shapeById('d') as DimensionShape;
      expect(d.p1, dim.p1);
      expect(d.p2, dim.p2);
      expect(d.place, dim.place);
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

  group('seleção múltipla', () {
    EditorController withShapes() {
      final c = makeController();
      c.document.shapes = const [
        LineShape(id: 'a', layer: 0, a: Vec2(0, 0), b: Vec2(100, 0)),
        RectShape(id: 'b', layer: 0, origin: Vec2(200, 0), width: 100, height: 100),
        CircleShape(id: 'c', layer: 1, center: Vec2(500, 500), radius: 50),
      ];
      return c;
    }

    test('caixa da esquerda para a direita pega só o que está inteiro dentro', () {
      final c = withShapes();
      c.startMarquee(const Vec2(-10, -10));
      c.updateMarquee(const Vec2(350, 60)); // inclui a linha; o retângulo só em parte
      c.endMarquee();
      expect(c.selectedIds, {'a'});
      expect(c.marqueeBox, isNull);
    });

    test('caixa da direita para a esquerda também pega o que toca', () {
      final c = withShapes();
      c.startMarquee(const Vec2(350, 60));
      c.updateMarquee(const Vec2(-10, -10));
      expect(c.marqueeCrossing, isTrue);
      c.endMarquee();
      expect(c.selectedIds, {'a', 'b'});
    });

    test('caixa aditiva mantém a seleção anterior', () {
      final c = withShapes()..select('c');
      c.startMarquee(const Vec2(-10, -10), additive: true);
      c.updateMarquee(const Vec2(150, 20));
      c.endMarquee();
      expect(c.selectedIds, {'a', 'c'});
    });

    test('alternar, selecionar tudo e excluir vários de uma vez', () {
      final c = withShapes();
      c.select('a');
      c.toggleSelect('b');
      expect(c.selectedIds, {'a', 'b'});
      expect(c.selected, isNull); // mais de um: sem objeto único
      c.toggleSelect('a');
      expect(c.selectedIds, {'b'});

      c.selectAll();
      expect(c.selectionCount, 3);
      c.deleteSelected();
      expect(c.document.shapes, isEmpty);
      c.undo();
      expect(c.document.shapes.length, 3);
    });

    test('mover vários objetos é um único passo de desfazer', () {
      final c = withShapes()..selectAll();
      c.beginMove();
      c.moveSelected(const Vec2(10, 10));
      c.moveSelected(const Vec2(5, 0));
      c.endMove();
      expect((c.document.shapes.first as LineShape).a, const Vec2(15, 10));
      expect((c.document.shapes.last as CircleShape).center, const Vec2(515, 510));
      c.undo();
      expect((c.document.shapes.first as LineShape).a, const Vec2(0, 0));
      expect(c.canUndo, isFalse);
    });
  });

  group('alças', () {
    test('arrastar a extremidade da linha', () {
      final c = makeController();
      c.document.shapes = const [LineShape(id: 'a', layer: 0, a: Vec2(0, 0), b: Vec2(100, 0))];
      c.select('a');
      expect(c.handleAt(const Vec2(101, 2)), 1);
      expect(c.handleAt(const Vec2(50, 400)), isNull);

      c.beginHandleDrag(1);
      c.dragHandle(const Vec2(100, 100));
      c.endMove();
      expect((c.document.shapes.single as LineShape).b, const Vec2(100, 100));
      c.undo();
      expect((c.document.shapes.single as LineShape).b, const Vec2(100, 0));
    });

    test('arrastar o ponto médio divide a linha em duas', () {
      final c = makeController();
      c.document.shapes = const [LineShape(id: 'a', layer: 0, a: Vec2(0, 0), b: Vec2(100, 0))];
      c.select('a');
      expect(c.handleAt(const Vec2(50, 1)), 2);

      c.beginHandleDrag(2);
      c.dragHandle(const Vec2(50, 40));
      c.dragHandle(const Vec2(50, 60)); // continuar arrastando não cria uma terceira
      c.endMove();

      expect(c.document.shapes.length, 2);
      final head = c.document.shapes[0] as LineShape;
      final tail = c.document.shapes[1] as LineShape;
      expect(head.a, const Vec2(0, 0));
      expect(head.b, const Vec2(50, 60));
      expect(tail.a, const Vec2(50, 60));
      expect(tail.b, const Vec2(100, 0));
      expect(c.selectionCount, 2);

      c.undo();
      expect(c.document.shapes.length, 1);
      expect((c.document.shapes.single as LineShape).b, const Vec2(100, 0));
    });

    test('alça não é arrastada durante a própria captura de pontos', () {
      final c = makeController()..snapEndpoint = true;
      c.document.shapes = const [LineShape(id: 'a', layer: 0, a: Vec2(0, 0), b: Vec2(100, 0))];
      c.select('a');
      c.beginHandleDrag(1);
      c.dragHandle(const Vec2(2, 2)); // perto do próprio ponto A: não gruda nele
      c.endMove();
      expect((c.document.shapes.single as LineShape).b, const Vec2(2, 2));
    });

    test('só há alças com um objeto selecionado', () {
      final c = makeController();
      c.document.shapes = const [
        LineShape(id: 'a', layer: 0, a: Vec2(0, 0), b: Vec2(100, 0)),
        LineShape(id: 'b', layer: 0, a: Vec2(0, 50), b: Vec2(100, 50)),
      ];
      c.selectAll();
      expect(c.handleAt(const Vec2(100, 0)), isNull);
    });
  });

  group('captura de pontos', () {
    test('ponto médio, centro e interseção', () {
      final c = makeController()
        ..snapMidpoint = true
        ..snapCenter = true
        ..snapIntersection = true;
      c.document.shapes = const [
        LineShape(id: 'a', layer: 0, a: Vec2(0, 0), b: Vec2(1000, 0)),
        LineShape(id: 'b', layer: 0, a: Vec2(300, -500), b: Vec2(300, 700)),
        CircleShape(id: 'c', layer: 0, center: Vec2(3000, 3000), radius: 200),
      ];
      expect(c.snapPoint(const Vec2(505, 20)), const Vec2(500, 0));
      expect(c.snapKind, SnapKind.midpoint);

      expect(c.snapPoint(const Vec2(305, 8)), const Vec2(300, 0));
      expect(c.snapKind, SnapKind.intersection);

      expect(c.snapPoint(const Vec2(3010, 2990)), const Vec2(3000, 3000));
      expect(c.snapKind, SnapKind.center);
    });

    test('a distância de captura é configurável', () {
      final c = makeController()..snapEndpoint = true;
      c.document.shapes = const [LineShape(id: 'a', layer: 0, a: Vec2(0, 0), b: Vec2(1000, 0))];
      // 0,1 px/mm: 200 mm = 20 px
      c.setSnapRadius(14);
      expect(c.snapPoint(const Vec2(1200, 0)), const Vec2(1200, 0));
      c.setSnapRadius(30);
      expect(c.snapPoint(const Vec2(1200, 0)), const Vec2(1000, 0));
    });

    test('grade fixa escolhida pelo usuário', () {
      final c = makeController()
        ..snapGrid = true
        ..setGridStep(50);
      expect(c.gridStepMm, 50);
      expect(c.snapPoint(const Vec2(130, 290)), const Vec2(150, 300));
      c.setGridStep(null);
      expect(c.gridStepMm, c.autoGridStepMm);
    });

    test('as opções são salvas e restauradas', () {
      final c = makeController()
        ..snapMidpoint = false
        ..setSnapRadius(20)
        ..setGridStep(100)
        ..toggleRulers();
      final saved = c.prefsToJson();

      final other = makeController()..applyPrefs(Map<String, dynamic>.of(saved));
      expect(other.snapRadiusPx, 20);
      expect(other.customGridMm, 100);
      expect(other.showRulers, isFalse);
      expect(other.snapMidpoint, isFalse);
    });
  });

  group('estilo e propriedades', () {
    test('estilo vale para toda a seleção e entra no histórico', () {
      final c = makeController();
      c.document.shapes = const [
        LineShape(id: 'a', layer: 0, a: Vec2(0, 0), b: Vec2(100, 0)),
        LineShape(id: 'b', layer: 0, a: Vec2(0, 50), b: Vec2(100, 50)),
      ];
      c.selectAll();
      c.setStyle(color: 0xFFE5484D, dash: LineDash.dashed);
      expect(c.document.shapes.every((s) => s.style.color == 0xFFE5484D), isTrue);
      expect(c.document.shapes.every((s) => s.style.dash == LineDash.dashed), isTrue);

      c.setStyle(resetColor: true);
      expect(c.document.shapes.first.style.color, isNull);

      c.undo();
      expect(c.document.shapes.first.style.color, 0xFFE5484D);
    });

    test('arrastar a espessura gera um único passo de desfazer', () {
      final c = makeController();
      c.document.shapes = const [LineShape(id: 'a', layer: 0, a: Vec2(0, 0), b: Vec2(100, 0))];
      c.select('a');
      c.beginEdit();
      for (final w in [1.0, 2.0, 3.0, 4.0]) {
        c.setStyle(width: w, record: false);
      }
      expect(c.document.shapes.single.style.width, 4.0);
      c.undo();
      expect(c.document.shapes.single.style.width, isNull);
      expect(c.canUndo, isFalse);
    });

    test('editar a geometria pelo painel', () {
      final c = makeController();
      c.document.shapes = const [
        RectShape(id: 'r', layer: 0, origin: Vec2(0, 0), width: 100, height: 50),
      ];
      c.updateShape(
        const RectShape(id: 'r', layer: 0, origin: Vec2(10, 20), width: 300, height: 50),
      );
      expect((c.document.shapes.single as RectShape).width, 300);
      c.undo();
      expect((c.document.shapes.single as RectShape).width, 100);
    });
  });

  group('camadas', () {
    test('adicionar torna a nova camada ativa e desfazer a remove', () {
      final c = makeController();
      expect(c.document.layerCount, 3);
      final index = c.addLayer();
      expect(index, 3);
      expect(c.activeLayer, 3);
      c.undo();
      expect(c.document.layerCount, 3);
      expect(c.activeLayer, 2);
    });

    test('excluir camada apaga os objetos dela e desfazer traz de volta', () {
      final c = makeController();
      c.document.shapes = const [
        LineShape(id: 'a', layer: 0, a: Vec2(0, 0), b: Vec2(1, 1)),
        LineShape(id: 'b', layer: 1, a: Vec2(0, 0), b: Vec2(1, 1)),
        LineShape(id: 'c', layer: 2, a: Vec2(0, 0), b: Vec2(1, 1)),
      ];
      c.select('b');
      c.setActiveLayer(2);
      expect(c.removeLayer(1), isTrue);
      expect(c.document.shapes.map((s) => s.id), ['a', 'c']);
      expect(c.selectedId, isNull);
      expect(c.activeLayer, 1); // a camada 2 virou a 1

      c.undo();
      expect(c.document.shapes.length, 3);
      expect(c.document.layerCount, 3);
    });

    test('nome e cor da camada; nome vazio volta ao padrão', () {
      final c = makeController();
      c.renameLayer(0, '  Estrutura ');
      expect(c.document.layers[0].name, 'Estrutura');
      c.renameLayer(0, '   ');
      expect(c.document.layers[0].name, isNull);
      c.setLayerColor(1, 0xFF30A46C);
      expect(c.document.layers[1].color, 0xFF30A46C);
    });

    test('ocultar uma camada não é desfeito junto com o desenho', () {
      final c = makeController()..setTool(Tool.line);
      c.startDraw(const Vec2(0, 0));
      c.updateDraw(const Vec2(1000, 0));
      c.endDraw();
      c.setLayerVisible(1, false);
      c.undo();
      expect(c.document.layers[1].visible, isFalse);
    });

    test('não exclui a última camada', () {
      final c = makeController();
      expect(c.removeLayer(0), isTrue);
      expect(c.removeLayer(0), isTrue);
      expect(c.removeLayer(0), isFalse);
      expect(c.document.layerCount, 1);
    });
  });
}
