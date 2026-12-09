import 'dart:math' as math;

/// Ponto/vetor 2D em milímetros (coordenadas do desenho, Y para baixo).
class Vec2 {
  const Vec2(this.x, this.y);

  final double x;
  final double y;

  static const zero = Vec2(0, 0);

  Vec2 operator +(Vec2 o) => Vec2(x + o.x, y + o.y);
  Vec2 operator -(Vec2 o) => Vec2(x - o.x, y - o.y);
  Vec2 operator *(double k) => Vec2(x * k, y * k);

  double distanceTo(Vec2 o) {
    final dx = x - o.x;
    final dy = y - o.y;
    return math.sqrt(dx * dx + dy * dy);
  }

  List<double> toJson() => [x, y];

  factory Vec2.fromJson(Object? json) {
    final list = (json as List).cast<num>();
    return Vec2(list[0].toDouble(), list[1].toDouble());
  }

  @override
  bool operator ==(Object other) => other is Vec2 && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'Vec2($x, $y)';
}

/// Caixa envolvente alinhada aos eixos.
class BBox {
  const BBox(this.x, this.y, this.width, this.height);

  final double x;
  final double y;
  final double width;
  final double height;

  double get right => x + width;
  double get bottom => y + height;
  Vec2 get center => Vec2(x + width / 2, y + height / 2);

  BBox union(BBox o) {
    final l = math.min(x, o.x);
    final t = math.min(y, o.y);
    final r = math.max(right, o.right);
    final b = math.max(bottom, o.bottom);
    return BBox(l, t, r - l, b - t);
  }
}

/// Distância de [p] ao segmento [a]-[b].
double distanceToSegment(Vec2 p, Vec2 a, Vec2 b) {
  final dx = b.x - a.x;
  final dy = b.y - a.y;
  final len2 = dx * dx + dy * dy;
  if (len2 == 0) return p.distanceTo(a);
  final t = (((p.x - a.x) * dx + (p.y - a.y) * dy) / len2).clamp(0.0, 1.0).toDouble();
  return p.distanceTo(Vec2(a.x + t * dx, a.y + t * dy));
}

/// Objeto desenhável. Imutável: editar significa criar uma cópia.
sealed class Shape {
  const Shape({required this.id, required this.layer});

  final String id;
  final int layer;

  String get kind;
  BBox get bounds;

  /// Pontos de captura (snap): extremos, cantos, centros.
  List<Vec2> get snapPoints;

  Shape translated(Vec2 delta);
  Shape onLayer(int layer);

  /// Verdadeiro se [p] está a até [tolerance] mm do contorno.
  bool hitTest(Vec2 p, double tolerance);

  Map<String, dynamic> toJson();

  static Shape fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String;
    final layer = (json['layer'] as num?)?.toInt() ?? 0;
    switch (json['type']) {
      case 'line':
        return LineShape(
          id: id,
          layer: layer,
          a: Vec2.fromJson(json['a']),
          b: Vec2.fromJson(json['b']),
        );
      case 'rect':
        return RectShape(
          id: id,
          layer: layer,
          origin: Vec2.fromJson(json['o']),
          width: (json['w'] as num).toDouble(),
          height: (json['h'] as num).toDouble(),
        );
      case 'circle':
        return CircleShape(
          id: id,
          layer: layer,
          center: Vec2.fromJson(json['c']),
          radius: (json['r'] as num).toDouble(),
        );
      default:
        throw FormatException('Tipo de objeto desconhecido: ${json['type']}');
    }
  }
}

class LineShape extends Shape {
  const LineShape({
    required super.id,
    required super.layer,
    required this.a,
    required this.b,
  });

  final Vec2 a;
  final Vec2 b;

  double get length => a.distanceTo(b);

  @override
  String get kind => 'line';

  @override
  BBox get bounds => BBox(
        math.min(a.x, b.x),
        math.min(a.y, b.y),
        (a.x - b.x).abs(),
        (a.y - b.y).abs(),
      );

  @override
  List<Vec2> get snapPoints => [a, b, Vec2((a.x + b.x) / 2, (a.y + b.y) / 2)];

  @override
  Shape translated(Vec2 d) => LineShape(id: id, layer: layer, a: a + d, b: b + d);

  @override
  Shape onLayer(int layer) => LineShape(id: id, layer: layer, a: a, b: b);

  @override
  bool hitTest(Vec2 p, double tolerance) => distanceToSegment(p, a, b) <= tolerance;

  @override
  Map<String, dynamic> toJson() =>
      {'type': 'line', 'id': id, 'layer': layer, 'a': a.toJson(), 'b': b.toJson()};
}

class RectShape extends Shape {
  const RectShape({
    required super.id,
    required super.layer,
    required this.origin,
    required this.width,
    required this.height,
  });

  /// Cria um retângulo normalizado a partir de dois cantos opostos.
  factory RectShape.fromCorners({
    required String id,
    required int layer,
    required Vec2 p,
    required Vec2 q,
  }) =>
      RectShape(
        id: id,
        layer: layer,
        origin: Vec2(math.min(p.x, q.x), math.min(p.y, q.y)),
        width: (p.x - q.x).abs(),
        height: (p.y - q.y).abs(),
      );

  /// Canto superior esquerdo.
  final Vec2 origin;
  final double width;
  final double height;

  @override
  String get kind => 'rect';

  @override
  BBox get bounds => BBox(origin.x, origin.y, width, height);

  List<Vec2> get corners => [
        origin,
        Vec2(origin.x + width, origin.y),
        Vec2(origin.x + width, origin.y + height),
        Vec2(origin.x, origin.y + height),
      ];

  @override
  List<Vec2> get snapPoints => [
        ...corners,
        Vec2(origin.x + width / 2, origin.y + height / 2),
      ];

  @override
  Shape translated(Vec2 d) =>
      RectShape(id: id, layer: layer, origin: origin + d, width: width, height: height);

  @override
  Shape onLayer(int layer) =>
      RectShape(id: id, layer: layer, origin: origin, width: width, height: height);

  @override
  bool hitTest(Vec2 p, double tolerance) {
    final c = corners;
    for (var i = 0; i < 4; i++) {
      if (distanceToSegment(p, c[i], c[(i + 1) % 4]) <= tolerance) return true;
    }
    return false;
  }

  @override
  Map<String, dynamic> toJson() => {
        'type': 'rect',
        'id': id,
        'layer': layer,
        'o': origin.toJson(),
        'w': width,
        'h': height,
      };
}

class CircleShape extends Shape {
  const CircleShape({
    required super.id,
    required super.layer,
    required this.center,
    required this.radius,
  });

  final Vec2 center;
  final double radius;

  @override
  String get kind => 'circle';

  @override
  BBox get bounds => BBox(center.x - radius, center.y - radius, radius * 2, radius * 2);

  @override
  List<Vec2> get snapPoints => [
        center,
        Vec2(center.x + radius, center.y),
        Vec2(center.x - radius, center.y),
        Vec2(center.x, center.y + radius),
        Vec2(center.x, center.y - radius),
      ];

  @override
  Shape translated(Vec2 d) =>
      CircleShape(id: id, layer: layer, center: center + d, radius: radius);

  @override
  Shape onLayer(int layer) =>
      CircleShape(id: id, layer: layer, center: center, radius: radius);

  @override
  bool hitTest(Vec2 p, double tolerance) =>
      (p.distanceTo(center) - radius).abs() <= tolerance;

  @override
  Map<String, dynamic> toJson() => {
        'type': 'circle',
        'id': id,
        'layer': layer,
        'c': center.toJson(),
        'r': radius,
      };
}

int _idCounter = 0;

/// Identificador único simples para objetos e desenhos.
String newId() =>
    '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${(_idCounter++).toRadixString(36)}';
