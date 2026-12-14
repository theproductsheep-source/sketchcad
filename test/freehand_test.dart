import 'package:flutter_test/flutter_test.dart';
import 'package:sketchcad/core/freehand.dart';
import 'package:sketchcad/core/geometry.dart';

void main() {
  test('simplificar mantém as pontas e remove pontos alinhados', () {
    final pts = [for (var i = 0; i <= 10; i++) Vec2(i.toDouble(), 0)];
    final out = simplifyStroke(StrokePoints(pts), 0.1);
    expect(out.points, [const Vec2(0, 0), const Vec2(10, 0)]);
  });

  test('simplificar mantém os cantos', () {
    final pts = [
      for (var i = 0; i <= 5; i++) Vec2(i.toDouble(), 0),
      for (var i = 1; i <= 5; i++) Vec2(5, i.toDouble()),
    ];
    final out = simplifyStroke(StrokePoints(pts), 0.1);
    expect(out.points, [const Vec2(0, 0), const Vec2(5, 0), const Vec2(5, 5)]);
  });

  test('a pressão acompanha os pontos mantidos', () {
    final pts = [const Vec2(0, 0), const Vec2(5, 0), const Vec2(10, 0)];
    final out = simplifyStroke(StrokePoints(pts, [0.1, 0.5, 0.9]), 0.1);
    expect(out.points.length, 2);
    expect(out.pressures, [0.1, 0.9]);
  });

  test('suavizar mantém as pontas e aumenta o número de pontos', () {
    final pts = [const Vec2(0, 0), const Vec2(10, 0), const Vec2(10, 10)];
    final out = smoothStroke(StrokePoints(pts, [0, 0.5, 1]), 2);
    expect(out.points.first, const Vec2(0, 0));
    expect(out.points.last, const Vec2(10, 10));
    expect(out.points.length, greaterThan(3));
    expect(out.pressures!.length, out.points.length);
  });

  test('FreehandShape: json, caixa e hit test', () {
    final s = FreehandShape(
      id: 'a',
      layer: 0,
      points: const [Vec2(0, 0), Vec2(10, 0), Vec2(10, 10)],
      pressures: const [0.2, 0.5, 0.8],
    );
    final back = Shape.fromJson(s.toJson()) as FreehandShape;
    expect(back.points, s.points);
    expect(back.pressures, s.pressures);
    expect(s.bounds.width, 10);
    expect(s.hitTest(const Vec2(5, 0.5), 1), isTrue);
    expect(s.hitTest(const Vec2(0, 10), 1), isFalse);
    expect(s.segments, isEmpty);
    expect(s.endpoints, [const Vec2(0, 0), const Vec2(10, 10)]);
  });
}
