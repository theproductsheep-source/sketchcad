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
      expect(rect.snapPoints.length, 5);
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
        layerVisible: [true, false, true],
      );
      final copy = SketchDocument.fromJson(doc.toJson());
      expect(copy.name, 'planta');
      expect(copy.unit, LengthUnit.m);
      expect(copy.page, PageSize.a3);
      expect(copy.shapes.length, doc.shapes.length);
      expect(copy.layerVisible, [true, false, true]);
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
      doc.layerVisible[1] = false;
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
}
