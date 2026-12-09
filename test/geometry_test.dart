import 'package:flutter_test/flutter_test.dart';
import 'package:sketchcad/core/document.dart';
import 'package:sketchcad/core/geometry.dart';
import 'package:sketchcad/core/units.dart';

void main() {
  group('Shape', () {
    test('linha: caixa envolvente e hit test', () {
      const line = LineShape(id: 'l', layer: 0, a: Vec2(0, 0), b: Vec2(100, 0));
      expect(line.bounds.width, 100);
      expect(line.bounds.height, 0);
      expect(line.hitTest(const Vec2(50, 3), 5), isTrue);
      expect(line.hitTest(const Vec2(50, 8), 5), isFalse);
      expect(line.hitTest(const Vec2(120, 0), 5), isFalse);
    });

    test('retângulo: fromCorners normaliza e só acerta o contorno', () {
      final rect = RectShape.fromCorners(
        id: 'r',
        layer: 0,
        p: const Vec2(100, 80),
        q: const Vec2(0, 0),
      );
      expect(rect.origin, const Vec2(0, 0));
      expect(rect.width, 100);
      expect(rect.height, 80);
      expect(rect.hitTest(const Vec2(50, 1), 3), isTrue);
      expect(rect.hitTest(const Vec2(50, 40), 3), isFalse);
      expect(rect.endpoints.length, 4);
      expect(rect.midpoints.length, 4);
      expect(rect.centers.length, 1);
      expect(rect.snapPoints.length, 9);
    });

    test('círculo: hit test no contorno e translação', () {
      const circle = CircleShape(id: 'c', layer: 0, center: Vec2(0, 0), radius: 10);
      expect(circle.hitTest(const Vec2(10, 0), 1), isTrue);
      expect(circle.hitTest(const Vec2(0, 0), 1), isFalse);
      final moved = circle.translated(const Vec2(5, 5)) as CircleShape;
      expect(moved.center, const Vec2(5, 5));
      expect(moved.radius, 10);
    });

    test('ida e volta em JSON preserva os objetos', () {
      final shapes = <Shape>[
        const LineShape(id: 'a', layer: 2, a: Vec2(1, 2), b: Vec2(3, 4)),
        const RectShape(id: 'b', layer: 1, origin: Vec2(5, 6), width: 7, height: 8),
        const CircleShape(id: 'c', layer: 0, center: Vec2(9, 10), radius: 11),
      ];
      for (final s in shapes) {
        final copy = Shape.fromJson(s.toJson());
        expect(copy.toJson(), s.toJson());
        expect(copy.runtimeType, s.runtimeType);
      }
    });
  });

  group('SketchDocument', () {
    test('ida e volta em JSON', () {
      final doc = SketchDocument(
        id: 'd1',
        name: 'planta',
        unit: LengthUnit.m,
        page: PageSize.a3,
        shapes: TemplateKind.plan.seedShapes(),
        layers: [Layer(builtin: 0), Layer(builtin: 1, visible: false, color: 0xFFE5484D), Layer(name: 'extra')],
      );
      final copy = SketchDocument.fromJson(doc.toJson());
      expect(copy.name, 'planta');
      expect(copy.unit, LengthUnit.m);
      expect(copy.page, PageSize.a3);
      expect(copy.shapes.length, doc.shapes.length);
      expect(copy.layers.length, 3);
      expect(copy.layers[1].visible, isFalse);
      expect(copy.layers[1].color, 0xFFE5484D);
      expect(copy.layers[2].name, 'extra');
    });

    test('camadas ocultas ficam fora dos objetos visíveis e da caixa', () {
      final doc = SketchDocument(
        id: 'd2',
        name: 'x',
        unit: LengthUnit.cm,
        shapes: const [
          RectShape(id: 'a', layer: 0, origin: Vec2(0, 0), width: 10, height: 10),
          RectShape(id: 'b', layer: 1, origin: Vec2(100, 100), width: 10, height: 10),
        ],
      );
      expect(doc.visibleShapes.length, 2);
      doc.layers[1].visible = false;
      expect(doc.visibleShapes.length, 1);
      expect(doc.contentBounds!.right, 10);
    });

    test('todos os modelos geram objetos válidos', () {
      expect(TemplateKind.blank.seedShapes(), isEmpty);
      for (final t in [TemplateKind.plan, TemplateKind.part, TemplateKind.free]) {
        expect(t.seedShapes(), isNotEmpty);
      }
    });
  });

  group('estilo', () {
    test('estilo padrão não vai para o JSON e o personalizado volta igual', () {
      const plain = LineShape(id: 'a', layer: 0, a: Vec2(0, 0), b: Vec2(1, 1));
      expect(plain.toJson().containsKey('color'), isFalse);
      expect(plain.toJson().containsKey('lw'), isFalse);
      expect(plain.toJson().containsKey('dash'), isFalse);

      final styled = plain.withStyle(
        const ShapeStyle(color: 0xFF2F6FED, width: 3.5, dash: LineDash.dotted),
      );
      final copy = Shape.fromJson(styled.toJson());
      expect(copy.style, styled.style);
      expect(copy.style.dash, LineDash.dotted);
    });

    test('copyWith do estilo pode voltar ao padrão', () {
      const style = ShapeStyle(color: 1, width: 2);
      final reset = style.copyWith(resetColor: true, resetWidth: true);
      expect(reset.color, isNull);
      expect(reset.width, isNull);
    });
  });

  group('alças e seleção por caixa', () {
    test('linha: mover extremidade e ângulo', () {
      const line = LineShape(id: 'l', layer: 0, a: Vec2(0, 0), b: Vec2(100, 0));
      expect(line.handles.length, 3);
      expect(line.handles[2], const Vec2(50, 0));
      final moved = line.moveHandle(1, const Vec2(100, -100)) as LineShape;
      expect(moved.b, const Vec2(100, -100));
      expect(moved.angleDegrees, closeTo(45, 1e-9)); // Y negativo = para cima
      expect(line.moveHandle(2, const Vec2(1, 1)), same(line));
    });

    test('retângulo: arrastar um canto mantém o oposto', () {
      const rect = RectShape(id: 'r', layer: 0, origin: Vec2(0, 0), width: 100, height: 50);
      final moved = rect.moveHandle(2, const Vec2(200, 80)) as RectShape;
      expect(moved.origin, const Vec2(0, 0));
      expect(moved.width, 200);
      expect(moved.height, 80);
      final flipped = rect.moveHandle(0, const Vec2(150, 90)) as RectShape;
      expect(flipped.origin, const Vec2(100, 50));
      expect(flipped.width, 50);
      expect(flipped.height, 40);
    });

    test('círculo: alça muda o raio', () {
      const circle = CircleShape(id: 'c', layer: 0, center: Vec2(10, 10), radius: 5);
      final bigger = circle.moveHandle(0, const Vec2(40, 10)) as CircleShape;
      expect(bigger.radius, 30);
      expect(bigger.center, const Vec2(10, 10));
    });

    test('janela pega só o que está dentro; cruzamento pega o que toca', () {
      const line = LineShape(id: 'l', layer: 0, a: Vec2(0, 0), b: Vec2(100, 0));
      const box = BBox(40, -10, 100, 20);
      expect(line.insideBox(box), isFalse);
      expect(line.touchesBox(box), isTrue);
      expect(line.insideBox(const BBox(-10, -10, 200, 20)), isTrue);
      expect(line.touchesBox(const BBox(0, 20, 100, 20)), isFalse);

      const rect = RectShape(id: 'r', layer: 0, origin: Vec2(0, 0), width: 100, height: 100);
      expect(rect.touchesBox(const BBox(40, 40, 10, 10)), isFalse); // caixa só no interior
      expect(rect.touchesBox(const BBox(-10, 40, 20, 10)), isTrue);

      const circle = CircleShape(id: 'c', layer: 0, center: Vec2(0, 0), radius: 10);
      expect(circle.touchesBox(const BBox(5, -2, 20, 4)), isTrue);
      expect(circle.touchesBox(const BBox(-2, -2, 4, 4)), isFalse);
    });
  });

  group('interseções', () {
    test('linhas que se cruzam', () {
      const a = LineShape(id: 'a', layer: 0, a: Vec2(0, 0), b: Vec2(10, 10));
      const b = LineShape(id: 'b', layer: 0, a: Vec2(0, 10), b: Vec2(10, 0));
      final points = shapeIntersections(a, b);
      expect(points.length, 1);
      expect(points.first.x, closeTo(5, 1e-9));
      expect(points.first.y, closeTo(5, 1e-9));
    });

    test('linhas paralelas e segmentos que não se alcançam', () {
      const a = LineShape(id: 'a', layer: 0, a: Vec2(0, 0), b: Vec2(10, 0));
      const b = LineShape(id: 'b', layer: 0, a: Vec2(0, 5), b: Vec2(10, 5));
      const c = LineShape(id: 'c', layer: 0, a: Vec2(20, -5), b: Vec2(20, 5));
      expect(shapeIntersections(a, b), isEmpty);
      expect(shapeIntersections(a, c), isEmpty);
    });

    test('linha com círculo e círculo com círculo', () {
      const circle = CircleShape(id: 'c', layer: 0, center: Vec2(0, 0), radius: 10);
      const line = LineShape(id: 'l', layer: 0, a: Vec2(-20, 0), b: Vec2(20, 0));
      expect(shapeIntersections(line, circle).length, 2);
      const other = CircleShape(id: 'o', layer: 0, center: Vec2(10, 0), radius: 10);
      expect(shapeIntersections(circle, other).length, 2);
    });
  });

  group('camadas do documento', () {
    test('desenhos antigos (versão 1) são migrados', () {
      final doc = SketchDocument.fromJson({
        'version': 1,
        'id': 'x',
        'name': 'antigo',
        'unit': 'cm',
        'page': 'unlimited',
        'layers': [true, false, true],
        'shapes': [
          {'type': 'line', 'id': 'a', 'layer': 1, 'a': [0, 0], 'b': [1, 1]},
        ],
      });
      expect(doc.layerCount, 3);
      expect(doc.layers[1].visible, isFalse);
      expect(doc.layers[0].builtin, 0);
      expect(doc.visibleShapes, isEmpty);
    });

    test('adicionar e remover camadas reindexa os objetos', () {
      final doc = SketchDocument(
        id: 'd',
        name: 'x',
        unit: LengthUnit.cm,
        shapes: const [
          LineShape(id: 'a', layer: 0, a: Vec2(0, 0), b: Vec2(1, 1)),
          LineShape(id: 'b', layer: 1, a: Vec2(0, 0), b: Vec2(1, 1)),
          LineShape(id: 'c', layer: 2, a: Vec2(0, 0), b: Vec2(1, 1)),
        ],
      );
      expect(doc.addLayer(), 3);
      expect(doc.layerCount, 4);

      expect(doc.removeLayer(1), isTrue);
      expect(doc.layerCount, 3);
      expect(doc.shapes.map((s) => s.id), ['a', 'c']);
      expect(doc.shapes.last.layer, 1); // a camada 2 virou a 1
    });

    test('não remove a última camada', () {
      final doc = SketchDocument(
        id: 'd',
        name: 'x',
        unit: LengthUnit.cm,
        layers: [Layer(name: 'única')],
      );
      expect(doc.removeLayer(0), isFalse);
      expect(doc.layerCount, 1);
    });
  });
}
