import 'dart:math' as math;

import 'geometry.dart';

/// Pontos de um traço à mão livre com a pressão (0 a 1) de cada um, se houver.
class StrokePoints {
  const StrokePoints(this.points, [this.pressures]);

  final List<Vec2> points;
  final List<double>? pressures;
}

/// Reduz o traço (Douglas-Peucker): descarta pontos que ficam a menos de
/// [tolerance] da reta entre os vizinhos mantidos. As pontas sempre ficam.
StrokePoints simplifyStroke(StrokePoints stroke, double tolerance) {
  final pts = stroke.points;
  if (pts.length <= 2 || tolerance <= 0) return stroke;
  final keep = List<bool>.filled(pts.length, false)
    ..[0] = true
    ..[pts.length - 1] = true;
  // Pilha em vez de recursão: traços longos teriam milhares de níveis.
  final stack = <(int, int)>[(0, pts.length - 1)];
  while (stack.isNotEmpty) {
    final (a, b) = stack.removeLast();
    var worst = -1.0;
    var index = -1;
    for (var i = a + 1; i < b; i++) {
      final d = distanceToSegment(pts[i], pts[a], pts[b]);
      if (d > worst) {
        worst = d;
        index = i;
      }
    }
    if (index >= 0 && worst > tolerance) {
      keep[index] = true;
      stack
        ..add((a, index))
        ..add((index, b));
    }
  }
  final outPts = <Vec2>[];
  final pr = stroke.pressures;
  final outPr = pr == null ? null : <double>[];
  for (var i = 0; i < pts.length; i++) {
    if (!keep[i]) continue;
    outPts.add(pts[i]);
    outPr?.add(pr![i]);
  }
  return StrokePoints(outPts, outPr);
}

/// Suaviza o traço cortando os cantos (Chaikin), [iterations] vezes. As pontas
/// ficam onde estão; cada passada aproximadamente dobra o número de pontos.
StrokePoints smoothStroke(StrokePoints stroke, int iterations) {
  var pts = stroke.points;
  var pr = stroke.pressures;
  for (var it = 0; it < iterations && pts.length > 2; it++) {
    final nextPts = <Vec2>[pts.first];
    final nextPr = pr == null ? null : <double>[pr.first];
    for (var i = 0; i + 1 < pts.length; i++) {
      final a = pts[i];
      final b = pts[i + 1];
      final q = Vec2(0.75 * a.x + 0.25 * b.x, 0.75 * a.y + 0.25 * b.y);
      final r = Vec2(0.25 * a.x + 0.75 * b.x, 0.25 * a.y + 0.75 * b.y);
      if (i > 0) {
        nextPts.add(q);
        nextPr?.add(0.75 * pr![i] + 0.25 * pr[i + 1]);
      }
      if (i + 1 < pts.length - 1) {
        nextPts.add(r);
        nextPr?.add(0.25 * pr![i] + 0.75 * pr[i + 1]);
      }
    }
    nextPts.add(pts.last);
    nextPr?.add(pr!.last);
    pts = nextPts;
    pr = nextPr;
  }
  return StrokePoints(pts, pr);
}

/// Tratamento final de um traço: simplifica e suaviza.
///
/// [smoothing] vai de 0 (fiel ao gesto) a 3 (bem suave); [scale] é a escala
/// da vista, para que a tolerância seja a mesma em pixels da tela.
StrokePoints finishStroke(StrokePoints raw, {required int smoothing, required double scale}) {
  final level = smoothing.clamp(0, 3);
  final tolerance = (0.35 + 0.45 * level) / math.max(scale, 1e-9);
  final simple = simplifyStroke(raw, tolerance);
  return smoothStroke(simple, level);
}
