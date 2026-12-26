import 'geometry.dart';

/// Motivo pelo qual um offset não pôde ser feito.
enum OffsetError {
  /// O tipo de objeto não aceita offset (por exemplo, cotas).
  unsupported,

  /// Offset para dentro maior que o objeto.
  tooSmall,

  /// O resultado se cruzaria ou degeneraria (a primeira versão não resolve).
  invalid,
}

class OffsetResult {
  const OffsetResult.ok(Shape this.shape) : error = null;
  const OffsetResult.fail(OffsetError this.error) : shape = null;

  final Shape? shape;
  final OffsetError? error;
}

/// Cópia paralela de [source] a [distance] mm, do lado onde está [side].
/// O novo objeto herda camada e estilo e recebe [id].
OffsetResult offsetShape(Shape source, double distance, Vec2 side, {required String id}) {
  if (!(distance > 0) || distance.isInfinite) return const OffsetResult.fail(OffsetError.invalid);
  switch (source) {
    case LineShape line:
      final len = line.length;
      if (len < 1e-9) return const OffsetResult.fail(OffsetError.invalid);
      final u = (line.b - line.a).unit;
      final n = Vec2(-u.y, u.x);
      final sign = (side - line.a).dot(n) >= 0 ? 1.0 : -1.0;
      final shift = n * (sign * distance);
      return OffsetResult.ok(LineShape(
        id: id,
        layer: source.layer,
        style: source.style,
        a: line.a + shift,
        b: line.b + shift,
      ));
    case RectShape rect:
      // O lado é lido no sistema do próprio retângulo (ele pode estar girado).
      final ls = rotateVec(side - rect.origin, -rect.angle);
      final inside = ls.x >= 0 && ls.x <= rect.width && ls.y >= 0 && ls.y <= rect.height;
      final w = inside ? rect.width - 2 * distance : rect.width + 2 * distance;
      final h = inside ? rect.height - 2 * distance : rect.height + 2 * distance;
      if (w <= 1e-9 || h <= 1e-9) return const OffsetResult.fail(OffsetError.tooSmall);
      final shift = inside ? distance : -distance;
      return OffsetResult.ok(RectShape(
        id: id,
        layer: source.layer,
        style: source.style,
        origin: rect.local(shift, shift),
        width: w,
        height: h,
        angle: rect.angle,
      ));
    case CircleShape circle:
      final inside = side.distanceTo(circle.center) < circle.radius;
      final r = inside ? circle.radius - distance : circle.radius + distance;
      if (r <= 1e-9) return const OffsetResult.fail(OffsetError.tooSmall);
      return OffsetResult.ok(CircleShape(
        id: id,
        layer: source.layer,
        style: source.style,
        center: circle.center,
        radius: r,
      ));
    case ArcShape arc:
      final inside = side.distanceTo(arc.center) < arc.radius;
      final r = inside ? arc.radius - distance : arc.radius + distance;
      if (r <= 1e-9) return const OffsetResult.fail(OffsetError.tooSmall);
      return OffsetResult.ok(ArcShape(
        id: id,
        layer: source.layer,
        style: source.style,
        center: arc.center,
        radius: r,
        start: arc.start,
        end: arc.end,
      ));
    case PolylineShape poly:
      return _offsetPolyline(poly, distance, side, id);
    case DimensionShape() || FreehandShape():
      return const OffsetResult.fail(OffsetError.unsupported);
  }
}

class _Line {
  _Line(this.a, this.b) : dir = (b - a).unit;
  final Vec2 a;
  final Vec2 b;
  final Vec2 dir;
}

OffsetResult _offsetPolyline(PolylineShape poly, double dist, Vec2 side, String id) {
  final segs = poly.segments;
  final m = segs.length;
  if (m == 0) return const OffsetResult.fail(OffsetError.invalid);
  for (final s in segs) {
    if (s.$1.distanceTo(s.$2) < 1e-9) return const OffsetResult.fail(OffsetError.invalid);
  }

  // Lado: o do segmento mais próximo de [side].
  var nearest = 0;
  var best = double.infinity;
  for (var i = 0; i < m; i++) {
    final d = distanceToSegment(side, segs[i].$1, segs[i].$2);
    if (d < best) {
      best = d;
      nearest = i;
    }
  }
  final nu = (segs[nearest].$2 - segs[nearest].$1).unit;
  final sign = (side - segs[nearest].$1).dot(Vec2(-nu.y, nu.x)) >= 0 ? 1.0 : -1.0;

  final lines = <_Line>[
    for (final s in segs)
      () {
        final u = (s.$2 - s.$1).unit;
        final shift = Vec2(-u.y, u.x) * (sign * dist);
        return _Line(s.$1 + shift, s.$2 + shift);
      }(),
  ];

  final starts = List<Vec2>.of([for (final l in lines) l.a]);
  final ends = List<Vec2>.of([for (final l in lines) l.b]);

  // Junção entre o segmento [i] e o seguinte (cantos em esquadro, com chanfro
  // quando a ponta ficaria longa demais).
  void join(int i, int j, Vec2 vertex) {
    final l1 = lines[i];
    final l2 = lines[j];
    final cross = l1.dir.x * l2.dir.y - l1.dir.y * l2.dir.x;
    if (cross.abs() < 1e-9) {
      // Colineares: o ponto é o mesmo. Inversão total: inválido (tratado adiante).
      return;
    }
    final w = l2.a - l1.a;
    final t = (w.x * l2.dir.y - w.y * l2.dir.x) / cross;
    final miter = l1.a + l1.dir * t;
    if (miter.distanceTo(vertex) > dist * 8) return; // chanfro: mantém as pontas
    ends[i] = miter;
    starts[j] = miter;
  }

  for (var i = 0; i < m - 1; i++) {
    join(i, i + 1, segs[i].$2);
  }
  if (poly.closed) join(m - 1, 0, segs[m - 1].$2);

  // Cada segmento tem de continuar apontando para o mesmo lado.
  for (var i = 0; i < m; i++) {
    if ((ends[i] - starts[i]).dot(lines[i].dir) <= 1e-9) {
      return const OffsetResult.fail(OffsetError.tooSmall);
    }
  }

  const eps = 1e-6;
  bool same(Vec2 p, Vec2 q) => p.distanceTo(q) < eps;
  final pts = <Vec2>[starts[0]];
  for (var i = 0; i < m; i++) {
    final isLast = i == m - 1;
    if (!(poly.closed && isLast && same(ends[i], starts[0])) && !same(ends[i], pts.last)) {
      pts.add(ends[i]);
    }
    if (!isLast && !same(starts[i + 1], pts.last)) pts.add(starts[i + 1]);
  }
  if (pts.length < (poly.closed ? 3 : 2)) return const OffsetResult.fail(OffsetError.invalid);

  final result = PolylineShape(
    id: id,
    layer: poly.layer,
    style: poly.style,
    points: pts,
    closed: poly.closed,
  );

  // Segmentos que não são vizinhos não podem se cruzar.
  final out = result.segments;
  for (var i = 0; i < out.length; i++) {
    for (var j = i + 2; j < out.length; j++) {
      if (poly.closed && i == 0 && j == out.length - 1) continue;
      if (segmentIntersection(out[i].$1, out[i].$2, out[j].$1, out[j].$2) != null) {
        return const OffsetResult.fail(OffsetError.invalid);
      }
    }
  }
  return OffsetResult.ok(result);
}
