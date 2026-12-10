import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:sketchcad/core/geometry.dart';
import 'package:sketchcad/core/offset.dart';

ArcShape topSemicircle() => ArcShape.throughPoints(
      id: 'a',
      layer: 0,
      p1: const Vec2(0, 0),
      pm: const Vec2(50, -50),
      p2: const Vec2(100, 0),
    )!;

void main() {
  group('Arco', () {
    test('por 3 pontos: centro, raio, abertura e pontos notáveis', () {
      final arc = topSemicircle();
      expect(arc.center.x, closeTo(50, 1e-9));
      expect(arc.center.y, closeTo(0, 1e-9));
      expect(arc.radius, closeTo(50, 1e-9));
      expect(arc.sweep, closeTo(math.pi, 1e-9));
      expect(arc.length, closeTo(50 * math.pi, 1e-9));
      expect(arc.midPoint.x, closeTo(50, 1e-9));
      expect(arc.midPoint.y, closeTo(-50, 1e-9));
      expect(arc.endpoints.length, 2);
      expect(arc.midpoints.length, 1);
      expect(arc.centers.length, 1);
    });

    test('três pontos alinhados não formam arco', () {
      final arc = ArcShape.throughPoints(
        id: 'a',
        layer: 0,
        p1: const Vec2(0, 0),
        pm: const Vec2(50, 0),
        p2: const Vec2(100, 0),
      );
      expect(arc, isNull);
    });

    test('hit test só na parte desenhada e caixa envolvente', () {
      final arc = topSemicircle();
      expect(arc.hitTest(const Vec2(50, -50), 1), isTrue);
      expect(arc.hitTest(const Vec2(50, 50), 1), isFalse);
      expect(arc.hitTest(const Vec2(50, 0), 1), isFalse);
      final box = arc.bounds;
      expect(box.x, closeTo(0, 1e-9));
      expect(box.y, closeTo(-50, 1e-9));
      expect(box.width, closeTo(100, 1e-9));
      expect(box.height, closeTo(50, 1e-9));
    });

    test('alça do meio refaz o arco mantendo as pontas', () {
      final arc = topSemicircle().moveHandle(2, const Vec2(50, -100)) as ArcShape;
      expect(arc.radius, closeTo(62.5, 1e-9));
      expect(arc.startPoint.x, closeTo(100, 1e-9));
      expect(arc.endPoint.x, closeTo(0, 1e-9));
    });

    test('por centro, início e fim', () {
      final arc = ArcShape.fromCenter(
        id: 'a',
        layer: 0,
        center: const Vec2(0, 0),
        from: const Vec2(10, 0),
        to: const Vec2(0, -10),
      )!;
      expect(arc.radius, closeTo(10, 1e-9));
      expect(arc.sweep, closeTo(math.pi / 2, 1e-9));
    });

    test('JSON de ida e volta', () {
      final arc = topSemicircle();
      final back = Shape.fromJson(arc.toJson()) as ArcShape;
      expect(back.center.x, closeTo(arc.center.x, 1e-9));
      expect(back.radius, closeTo(arc.radius, 1e-9));
      expect(back.start, closeTo(arc.start, 1e-9));
      expect(back.end, closeTo(arc.end, 1e-9));
    });
  });

  group('Polilinha', () {
    const pts = [Vec2(0, 0), Vec2(100, 0), Vec2(100, 100)];
    const poly = PolylineShape(id: 'p', layer: 0, points: pts);

    test('comprimento, segmentos e alças', () {
      expect(poly.length, closeTo(200, 1e-9));
      expect(poly.segments.length, 2);
      expect(poly.handles.length, 3 + 2);
      final closed = poly.withPoints(pts, closed: true);
      expect(closed.segments.length, 3);
      expect(closed.length, closeTo(200 + math.sqrt(20000), 1e-9));
      expect(closed.handles.length, 3 + 3);
    });

    test('inserir e remover vértices', () {
      final more = poly.withVertexInserted(0, const Vec2(50, 0));
      expect(more.vertexCount, 4);
      expect(more.points[1], const Vec2(50, 0));
      expect(more.withoutVertex(1)!.vertexCount, 3);
      expect(poly.withPoints(const [Vec2(0, 0), Vec2(1, 1)]).withoutVertex(0), isNull);
    });

    test('mover vértice e a alça do meio não muda a forma sozinha', () {
      final moved = poly.moveHandle(1, const Vec2(120, 0)) as PolylineShape;
      expect(moved.points[1], const Vec2(120, 0));
      expect(identical(poly.moveHandle(3, const Vec2(1, 1)), poly), isTrue);
    });

    test('JSON de ida e volta', () {
      final back = Shape.fromJson(poly.withPoints(pts, closed: true).toJson()) as PolylineShape;
      expect(back.points, pts);
      expect(back.closed, isTrue);
    });
  });

  group('Cota', () {
    test('valores medidos', () {
      const base = DimensionShape(
        id: 'd',
        layer: 0,
        dimKind: DimKind.aligned,
        p1: Vec2(0, 0),
        p2: Vec2(300, 400),
        place: Vec2(-50, 200),
      );
      expect(base.value, closeTo(500, 1e-9));
      expect(base.copyDim(dimKind: DimKind.horizontal).value, closeTo(300, 1e-9));
      expect(base.copyDim(dimKind: DimKind.vertical).value, closeTo(400, 1e-9));
      final radius = base.copyDim(dimKind: DimKind.radius, p2: const Vec2(50, 0));
      expect(radius.value, closeTo(50, 1e-9));
      expect(radius.copyDim(dimKind: DimKind.diameter).value, closeTo(100, 1e-9));
    });

    test('textos: medido, com unidade convertida e digitado', () {
      const dim = DimensionShape(
        id: 'd',
        layer: 0,
        dimKind: DimKind.aligned,
        p1: Vec2(0, 0),
        p2: Vec2(500, 0),
        place: Vec2(0, -30),
      );
      String fmt(double v, int d) => v.toStringAsFixed(d);
      expect(dim.label(fmt, (mm) => mm / 10), '50.0');
      expect(dim.copyDim(text: 'ABC').label(fmt, (mm) => mm), 'ABC');
      expect(dim.copyDim(dimKind: DimKind.radius).label(fmt, (mm) => mm), 'R500.0');
      expect(dim.copyDim(dimKind: DimKind.diameter).label(fmt, (mm) => mm), 'Ø1000.0');
    });

    test('angular: escolhe o arco do lado do ponto de posição', () {
      const up = DimensionShape(
        id: 'd',
        layer: 0,
        dimKind: DimKind.angular,
        p1: Vec2(0, 0),
        p2: Vec2(100, 0),
        p3: Vec2(0, -100),
        place: Vec2(50, -50),
      );
      expect(up.value, closeTo(90, 1e-6));
      expect(up.copyDim(place: const Vec2(50, 50)).value, closeTo(270, 1e-6));
      expect(up.geometry.arc, isNotNull);
      expect(up.geometry.arrows.length, 2);
    });

    test('geometria linear e distância da linha de cota', () {
      const dim = DimensionShape(
        id: 'd',
        layer: 0,
        dimKind: DimKind.horizontal,
        p1: Vec2(0, 0),
        p2: Vec2(100, 0),
        place: Vec2(50, -30),
      );
      final g = dim.geometry;
      expect(g.lines.length, 3);
      expect(g.arrows.length, 2);
      expect(g.textAt.x, closeTo(50, 1e-9));
      expect(g.textAt.y, closeTo(-30, 1e-9));
      expect(dim.offsetDistance, closeTo(30, 1e-9));
      expect(dim.withOffsetDistance(50).place.y, closeTo(-50, 1e-9));
    });

    test('não participa da captura e vai e volta em JSON', () {
      const dim = DimensionShape(
        id: 'd',
        layer: 1,
        dimKind: DimKind.angular,
        p1: Vec2(0, 0),
        p2: Vec2(100, 0),
        p3: Vec2(0, -100),
        place: Vec2(50, -50),
        text: 'x',
        decimals: 2,
        textSize: 15,
      );
      expect(dim.snapPoints, isEmpty);
      final back = Shape.fromJson(dim.toJson()) as DimensionShape;
      expect(back.dimKind, DimKind.angular);
      expect(back.p3, const Vec2(0, -100));
      expect(back.text, 'x');
      expect(back.decimals, 2);
      expect(back.textSize, 15);
      expect(back.layer, 1);
    });
  });

  group('Offset', () {
    test('linha: lado escolhido pelo ponto', () {
      const line = LineShape(id: 'l', layer: 2, a: Vec2(0, 0), b: Vec2(100, 0));
      final below = offsetShape(line, 5, const Vec2(50, 10), id: 'n').shape as LineShape;
      expect(below.a, const Vec2(0, 5));
      expect(below.b, const Vec2(100, 5));
      expect(below.layer, 2);
      final above = offsetShape(line, 5, const Vec2(50, -10), id: 'n').shape as LineShape;
      expect(above.a.y, -5);
    });

    test('retângulo: para dentro, para fora e grande demais', () {
      const rect = RectShape(id: 'r', layer: 0, origin: Vec2(0, 0), width: 100, height: 50);
      final inner = offsetShape(rect, 10, const Vec2(50, 25), id: 'n').shape as RectShape;
      expect(inner.origin, const Vec2(10, 10));
      expect(inner.width, 80);
      expect(inner.height, 30);
      final outer = offsetShape(rect, 10, const Vec2(200, 200), id: 'n').shape as RectShape;
      expect(outer.origin, const Vec2(-10, -10));
      expect(outer.width, 120);
      expect(outer.height, 70);
      final tooBig = offsetShape(rect, 30, const Vec2(50, 25), id: 'n');
      expect(tooBig.shape, isNull);
      expect(tooBig.error, OffsetError.tooSmall);
    });

    test('círculo e arco: raio muda, centro e ângulos ficam', () {
      const circle = CircleShape(id: 'c', layer: 0, center: Vec2(0, 0), radius: 50);
      expect((offsetShape(circle, 10, const Vec2(0, 0), id: 'n').shape as CircleShape).radius, 40);
      expect((offsetShape(circle, 10, const Vec2(80, 0), id: 'n').shape as CircleShape).radius, 60);
      expect(offsetShape(circle, 60, const Vec2(0, 0), id: 'n').error, OffsetError.tooSmall);

      final arc = topSemicircle();
      final out = offsetShape(arc, 10, const Vec2(50, -90), id: 'n').shape as ArcShape;
      expect(out.radius, closeTo(60, 1e-9));
      expect(out.start, closeTo(arc.start, 1e-9));
      expect(out.end, closeTo(arc.end, 1e-9));
    });

    test('polilinha aberta: cantos em esquadro', () {
      const poly = PolylineShape(
        id: 'p',
        layer: 0,
        points: [Vec2(0, 0), Vec2(100, 0), Vec2(100, 100)],
      );
      final r = offsetShape(poly, 10, const Vec2(50, -20), id: 'n').shape as PolylineShape;
      expect(r.points.length, 3);
      expect(r.points[0].x, closeTo(0, 1e-9));
      expect(r.points[0].y, closeTo(-10, 1e-9));
      expect(r.points[1].x, closeTo(110, 1e-9));
      expect(r.points[1].y, closeTo(-10, 1e-9));
      expect(r.points[2].x, closeTo(110, 1e-9));
      expect(r.points[2].y, closeTo(100, 1e-9));
    });

    test('polilinha fechada: para dentro e grande demais', () {
      const square = PolylineShape(
        id: 'p',
        layer: 0,
        closed: true,
        points: [Vec2(0, 0), Vec2(100, 0), Vec2(100, 100), Vec2(0, 100)],
      );
      final inner = offsetShape(square, 10, const Vec2(50, 50), id: 'n').shape as PolylineShape;
      expect(inner.closed, isTrue);
      expect(inner.points.length, 4);
      expect(inner.points[0].x, closeTo(10, 1e-9));
      expect(inner.points[0].y, closeTo(10, 1e-9));
      expect(inner.points[2].x, closeTo(90, 1e-9));
      expect(inner.points[2].y, closeTo(90, 1e-9));
      expect(offsetShape(square, 60, const Vec2(50, 50), id: 'n').error, isNotNull);
    });

    test('cota não aceita offset e distância inválida é recusada', () {
      const dim = DimensionShape(
        id: 'd',
        layer: 0,
        dimKind: DimKind.aligned,
        p1: Vec2(0, 0),
        p2: Vec2(10, 0),
        place: Vec2(0, 5),
      );
      expect(offsetShape(dim, 5, const Vec2(0, 0), id: 'n').error, OffsetError.unsupported);
      const line = LineShape(id: 'l', layer: 0, a: Vec2(0, 0), b: Vec2(100, 0));
      expect(offsetShape(line, 0, const Vec2(0, 5), id: 'n').error, OffsetError.invalid);
    });
  });
}
