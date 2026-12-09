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

  bool contains(Vec2 p, [double pad = 0]) =>
      p.x >= x - pad && p.x <= right + pad && p.y >= y - pad && p.y <= bottom + pad;

  bool containsBox(BBox o) => o.x >= x && o.y >= y && o.right <= right && o.bottom <= bottom;

  BBox inflate(double d) => BBox(x - d, y - d, width + 2 * d, height + 2 * d);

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

/// Traço do contorno.
enum LineDash {
  solid,
  dashed,
  dotted;

  static LineDash fromName(String? name) =>
      LineDash.values.firstWhere((d) => d.name == name, orElse: () => LineDash.solid);
}

/// Aparência de um objeto. `color` e `width` nulos significam "usar o padrão
/// da camada". A cor é um inteiro ARGB; a espessura é em pixels.
class ShapeStyle {
  const ShapeStyle({this.color, this.width, this.dash = LineDash.solid});

  final int? color;
  final double? width;
  final LineDash dash;

  bool get isDefault => color == null && width == null && dash == LineDash.solid;

  ShapeStyle copyWith({
    int? color,
    double? width,
    LineDash? dash,
    bool resetColor = false,
    bool resetWidth = false,
  }) =>
      ShapeStyle(
        color: resetColor ? null : (color ?? this.color),
        width: resetWidth ? null : (width ?? this.width),
        dash: dash ?? this.dash,
      );

  Map<String, dynamic> toJson() => {
        if (color != null) 'color': color,
        if (width != null) 'lw': width,
        if (dash != LineDash.solid) 'dash': dash.name,
      };

  factory ShapeStyle.fromJson(Map<String, dynamic> json) => ShapeStyle(
        color: (json['color'] as num?)?.toInt(),
        width: (json['lw'] as num?)?.toDouble(),
        dash: LineDash.fromName(json['dash'] as String?),
      );

  @override
  bool operator ==(Object other) =>
      other is ShapeStyle && other.color == color && other.width == width && other.dash == dash;

  @override
  int get hashCode => Object.hash(color, width, dash);
}

/// Segmento de reta (início, fim).
typedef Segment = (Vec2, Vec2);

/// Verdadeiro se o segmento [a]-[b] toca ou atravessa a caixa [box].
bool segmentIntersectsBox(Vec2 a, Vec2 b, BBox box) {
  var t0 = 0.0;
  var t1 = 1.0;
  final dx = b.x - a.x;
  final dy = b.y - a.y;

  bool clip(double p, double q) {
    if (p == 0) return q >= 0;
    final r = q / p;
    if (p < 0) {
      if (r > t1) return false;
      if (r > t0) t0 = r;
    } else {
      if (r < t0) return false;
      if (r < t1) t1 = r;
    }
    return true;
  }

  return clip(-dx, a.x - box.x) &&
      clip(dx, box.right - a.x) &&
      clip(-dy, a.y - box.y) &&
      clip(dy, box.bottom - a.y);
}

/// Ponto de cruzamento de dois segmentos, ou null.
Vec2? segmentIntersection(Vec2 p, Vec2 p2, Vec2 q, Vec2 q2) {
  final r = p2 - p;
  final s = q2 - q;
  final denom = r.x * s.y - r.y * s.x;
  if (denom.abs() < 1e-12) return null;
  final qp = q - p;
  final t = (qp.x * s.y - qp.y * s.x) / denom;
  final u = (qp.x * r.y - qp.y * r.x) / denom;
  if (t < 0 || t > 1 || u < 0 || u > 1) return null;
  return p + r * t;
}

List<Vec2> segmentCircleIntersections(Vec2 a, Vec2 b, Vec2 c, double radius) {
  final d = b - a;
  final f = a - c;
  final qa = d.x * d.x + d.y * d.y;
  if (qa < 1e-12) return const [];
  final qb = 2 * (f.x * d.x + f.y * d.y);
  final qc = f.x * f.x + f.y * f.y - radius * radius;
  final disc = qb * qb - 4 * qa * qc;
  if (disc < 0) return const [];
  final root = math.sqrt(disc);
  final out = <Vec2>[];
  for (final t in [(-qb - root) / (2 * qa), (-qb + root) / (2 * qa)]) {
    if (t >= 0 && t <= 1) out.add(a + d * t);
  }
  return out;
}

List<Vec2> circleCircleIntersections(Vec2 c1, double r1, Vec2 c2, double r2) {
  final d = c1.distanceTo(c2);
  if (d < 1e-9 || d > r1 + r2 || d < (r1 - r2).abs()) return const [];
  final a = (r1 * r1 - r2 * r2 + d * d) / (2 * d);
  final h2 = r1 * r1 - a * a;
  final h = h2 > 0 ? math.sqrt(h2) : 0.0;
  final mid = c1 + (c2 - c1) * (a / d);
  final ox = -(c2.y - c1.y) * (h / d);
  final oy = (c2.x - c1.x) * (h / d);
  final p1 = Vec2(mid.x + ox, mid.y + oy);
  if (h == 0) return [p1];
  return [p1, Vec2(mid.x - ox, mid.y - oy)];
}

/// Pontos onde os contornos de [a] e [b] se cruzam.
List<Vec2> shapeIntersections(Shape a, Shape b) {
  final out = <Vec2>[];
  for (final s in a.segments) {
    for (final t in b.segments) {
      final p = segmentIntersection(s.$1, s.$2, t.$1, t.$2);
      if (p != null) out.add(p);
    }
  }
  if (b is CircleShape) {
    for (final s in a.segments) {
      out.addAll(segmentCircleIntersections(s.$1, s.$2, b.center, b.radius));
    }
  }
  if (a is CircleShape) {
    for (final t in b.segments) {
      out.addAll(segmentCircleIntersections(t.$1, t.$2, a.center, a.radius));
    }
  }
  if (a is CircleShape && b is CircleShape) {
    out.addAll(circleCircleIntersections(a.center, a.radius, b.center, b.radius));
  }
  return out;
}

/// Objeto desenhável. Imutável: editar significa criar uma cópia.
sealed class Shape {
  const Shape({required this.id, required this.layer, this.style = const ShapeStyle()});

  final String id;

  /// Índice da camada na lista do desenho.
  final int layer;
  final ShapeStyle style;

  String get kind;
  BBox get bounds;

  /// Extremidades e cantos.
  List<Vec2> get endpoints;

  /// Pontos médios.
  List<Vec2> get midpoints;

  /// Centros.
  List<Vec2> get centers;

  /// Todos os pontos de captura (snap).
  List<Vec2> get snapPoints => [...endpoints, ...midpoints, ...centers];

  /// Segmentos que formam o contorno (vazio para o círculo).
  List<Segment> get segments;

  /// Alças que o usuário pode arrastar para editar o objeto.
  List<Vec2> get handles;

  Shape translated(Vec2 delta);

  /// Move a alça [index] para [to]. Alças que não mudam a forma por si só
  /// (como o ponto médio da linha) devolvem o próprio objeto.
  Shape moveHandle(int index, Vec2 to);

  Shape copyWith({int? layer, ShapeStyle? style});

  Shape onLayer(int layer) => copyWith(layer: layer);
  Shape withStyle(ShapeStyle style) => copyWith(style: style);

  /// Verdadeiro se [p] está a até [tolerance] mm do contorno.
  bool hitTest(Vec2 p, double tolerance);

  /// Seleção por janela: o objeto inteiro está dentro de [box].
  bool insideBox(BBox box) => box.containsBox(bounds);

  /// Seleção por cruzamento: o contorno toca [box].
  bool touchesBox(BBox box);

  Map<String, dynamic> toJson();

  static Shape fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String;
    final layer = (json['layer'] as num?)?.toInt() ?? 0;
    final style = ShapeStyle.fromJson(json);
    switch (json['type']) {
      case 'line':
        return LineShape(
          id: id,
          layer: layer,
          style: style,
          a: Vec2.fromJson(json['a']),
          b: Vec2.fromJson(json['b']),
        );
      case 'rect':
        return RectShape(
          id: id,
          layer: layer,
          style: style,
          origin: Vec2.fromJson(json['o']),
          width: (json['w'] as num).toDouble(),
          height: (json['h'] as num).toDouble(),
        );
      case 'circle':
        return CircleShape(
          id: id,
          layer: layer,
          style: style,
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
    super.style,
    required this.a,
    required this.b,
  });

  final Vec2 a;
  final Vec2 b;

  double get length => a.distanceTo(b);

  /// Ângulo em graus, de 0 a 360, no sentido anti-horário na tela
  /// (0° aponta para a direita).
  double get angleDegrees {
    final deg = math.atan2(-(b.y - a.y), b.x - a.x) * 180 / math.pi;
    final norm = deg < 0 ? deg + 360 : deg;
    return norm >= 360 ? 0 : norm;
  }

  Vec2 get mid => Vec2((a.x + b.x) / 2, (a.y + b.y) / 2);

  LineShape withPoints(Vec2 na, Vec2 nb) =>
      LineShape(id: id, layer: layer, style: style, a: na, b: nb);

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
  List<Vec2> get endpoints => [a, b];

  @override
  List<Vec2> get midpoints => [mid];

  @override
  List<Vec2> get centers => const [];

  @override
  List<Segment> get segments => [(a, b)];

  @override
  List<Vec2> get handles => [a, b, mid];

  @override
  Shape translated(Vec2 d) => withPoints(a + d, b + d);

  @override
  Shape moveHandle(int index, Vec2 to) => switch (index) {
        0 => withPoints(to, b),
        1 => withPoints(a, to),
        _ => this,
      };

  @override
  Shape copyWith({int? layer, ShapeStyle? style}) =>
      LineShape(id: id, layer: layer ?? this.layer, style: style ?? this.style, a: a, b: b);

  @override
  bool hitTest(Vec2 p, double tolerance) => distanceToSegment(p, a, b) <= tolerance;

  @override
  bool touchesBox(BBox box) => segmentIntersectsBox(a, b, box);

  @override
  Map<String, dynamic> toJson() => {
        'type': 'line',
        'id': id,
        'layer': layer,
        ...style.toJson(),
        'a': a.toJson(),
        'b': b.toJson(),
      };
}

class RectShape extends Shape {
  const RectShape({
    required super.id,
    required super.layer,
    super.style,
    required this.origin,
    required this.width,
    required this.height,
  });

  /// Cria um retângulo normalizado a partir de dois cantos opostos.
  factory RectShape.fromCorners({
    required String id,
    required int layer,
    ShapeStyle style = const ShapeStyle(),
    required Vec2 p,
    required Vec2 q,
  }) =>
      RectShape(
        id: id,
        layer: layer,
        style: style,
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
  List<Vec2> get endpoints => corners;

  @override
  List<Vec2> get midpoints {
    final c = corners;
    return [for (var i = 0; i < 4; i++) Vec2((c[i].x + c[(i + 1) % 4].x) / 2, (c[i].y + c[(i + 1) % 4].y) / 2)];
  }

  @override
  List<Vec2> get centers => [Vec2(origin.x + width / 2, origin.y + height / 2)];

  @override
  List<Segment> get segments {
    final c = corners;
    return [for (var i = 0; i < 4; i++) (c[i], c[(i + 1) % 4])];
  }

  @override
  List<Vec2> get handles => corners;

  @override
  Shape translated(Vec2 d) => RectShape(
        id: id,
        layer: layer,
        style: style,
        origin: origin + d,
        width: width,
        height: height,
      );

  @override
  Shape moveHandle(int index, Vec2 to) {
    if (index < 0 || index > 3) return this;
    final opposite = corners[(index + 2) % 4];
    return RectShape.fromCorners(id: id, layer: layer, style: style, p: to, q: opposite);
  }

  @override
  Shape copyWith({int? layer, ShapeStyle? style}) => RectShape(
        id: id,
        layer: layer ?? this.layer,
        style: style ?? this.style,
        origin: origin,
        width: width,
        height: height,
      );

  @override
  bool hitTest(Vec2 p, double tolerance) {
    for (final s in segments) {
      if (distanceToSegment(p, s.$1, s.$2) <= tolerance) return true;
    }
    return false;
  }

  @override
  bool touchesBox(BBox box) {
    for (final s in segments) {
      if (segmentIntersectsBox(s.$1, s.$2, box)) return true;
    }
    return false;
  }

  @override
  Map<String, dynamic> toJson() => {
        'type': 'rect',
        'id': id,
        'layer': layer,
        ...style.toJson(),
        'o': origin.toJson(),
        'w': width,
        'h': height,
      };
}

class CircleShape extends Shape {
  const CircleShape({
    required super.id,
    required super.layer,
    super.style,
    required this.center,
    required this.radius,
  });

  final Vec2 center;
  final double radius;

  @override
  String get kind => 'circle';

  @override
  BBox get bounds => BBox(center.x - radius, center.y - radius, radius * 2, radius * 2);

  List<Vec2> get quadrants => [
        Vec2(center.x + radius, center.y),
        Vec2(center.x, center.y + radius),
        Vec2(center.x - radius, center.y),
        Vec2(center.x, center.y - radius),
      ];

  @override
  List<Vec2> get endpoints => quadrants;

  @override
  List<Vec2> get midpoints => const [];

  @override
  List<Vec2> get centers => [center];

  @override
  List<Segment> get segments => const [];

  @override
  List<Vec2> get handles => quadrants;

  @override
  Shape translated(Vec2 d) =>
      CircleShape(id: id, layer: layer, style: style, center: center + d, radius: radius);

  @override
  Shape moveHandle(int index, Vec2 to) => CircleShape(
        id: id,
        layer: layer,
        style: style,
        center: center,
        radius: center.distanceTo(to),
      );

  @override
  Shape copyWith({int? layer, ShapeStyle? style}) => CircleShape(
        id: id,
        layer: layer ?? this.layer,
        style: style ?? this.style,
        center: center,
        radius: radius,
      );

  @override
  bool hitTest(Vec2 p, double tolerance) =>
      (p.distanceTo(center) - radius).abs() <= tolerance;

  @override
  bool touchesBox(BBox box) {
    final nx = center.x.clamp(box.x, box.right).toDouble();
    final ny = center.y.clamp(box.y, box.bottom).toDouble();
    final near = center.distanceTo(Vec2(nx, ny));
    var far = 0.0;
    for (final corner in [
      Vec2(box.x, box.y),
      Vec2(box.right, box.y),
      Vec2(box.right, box.bottom),
      Vec2(box.x, box.bottom),
    ]) {
      far = math.max(far, center.distanceTo(corner));
    }
    return near <= radius && far >= radius;
  }

  @override
  Map<String, dynamic> toJson() => {
        'type': 'circle',
        'id': id,
        'layer': layer,
        ...style.toJson(),
        'c': center.toJson(),
        'r': radius,
      };
}

int _idCounter = 0;

/// Identificador único simples para objetos e desenhos.
String newId() =>
    '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${(_idCounter++).toRadixString(36)}';
