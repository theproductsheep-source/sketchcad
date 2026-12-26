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

  double get length => math.sqrt(x * x + y * y);

  /// Vetor de comprimento 1 (ou (1, 0) se o vetor for nulo).
  Vec2 get unit {
    final l = length;
    return l < 1e-12 ? const Vec2(1, 0) : Vec2(x / l, y / l);
  }

  double dot(Vec2 o) => x * o.x + y * o.y;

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

/// Gira o vetor [v] pelo ângulo [a] (radianos, anti-horário na tela, com Y
/// para baixo).
Vec2 rotateVec(Vec2 v, double a) {
  final c = math.cos(a);
  final s = math.sin(a);
  return Vec2(v.x * c + v.y * s, -v.x * s + v.y * c);
}

/// Transformação do plano usada por mover, girar, escalar e espelhar.
///
/// Os ângulos seguem a convenção do app: radianos, anti-horário na tela
/// (0 = direita), com o eixo Y da tela para baixo.
class Transform2D {
  const Transform2D._(this._map, this._angle, this.flips, this.scale);

  /// Deslocamento por [d].
  factory Transform2D.translate(Vec2 d) =>
      Transform2D._((p) => p + d, (t) => t, false, 1);

  /// Giro de [angle] em torno de [center].
  factory Transform2D.rotate(Vec2 center, double angle) => Transform2D._(
        (p) => center + rotateVec(p - center, angle),
        (t) => t + angle,
        false,
        1,
      );

  /// Escala uniforme por [factor] (maior que zero) a partir de [center].
  factory Transform2D.scaleAbout(Vec2 center, double factor) => Transform2D._(
        (p) => center + (p - center) * factor,
        (t) => t,
        false,
        factor,
      );

  /// Espelho no eixo que passa por [a] e [b].
  factory Transform2D.mirror(Vec2 a, Vec2 b) {
    final phi = angleOf(a, b);
    final u = Vec2(math.cos(phi), -math.sin(phi));
    return Transform2D._(
      (p) {
        final d = p - a;
        return a + u * (2 * d.dot(u)) - d;
      },
      (t) => 2 * phi - t,
      true,
      1,
    );
  }

  final Vec2 Function(Vec2) _map;
  final double Function(double) _angle;

  /// Inverte a orientação (espelho).
  final bool flips;

  /// Fator de escala dos comprimentos.
  final double scale;

  Vec2 apply(Vec2 p) => _map(p);

  /// Novo ângulo de uma direção que tinha o ângulo [t].
  double mapAngle(double t) => _angle(t);
}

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

/// Ponto onde as retas infinitas que contêm [a] e [b] se cruzam, ou null se
/// forem paralelas.
Vec2? infiniteLineIntersection(Segment a, Segment b) {
  final r = a.$2 - a.$1;
  final s = b.$2 - b.$1;
  final denom = r.x * s.y - r.y * s.x;
  if (denom.abs() < 1e-12) return null;
  final qp = b.$1 - a.$1;
  final t = (qp.x * s.y - qp.y * s.x) / denom;
  return a.$1 + r * t;
}

/// Pontos onde os contornos de [a] e [b] se cruzam.
List<Vec2> shapeIntersections(Shape a, Shape b) {
  final ca = _roundOf(a), cb = _roundOf(b);
  final found = switch ((ca, cb)) {
    (null, null) => [
        for (final s in a.segments)
          for (final t in b.segments)
            if (segmentIntersection(s.$1, s.$2, t.$1, t.$2) case final p?) p,
      ],
    (null, final c?) => [
        for (final s in a.segments) ...segmentCircleIntersections(s.$1, s.$2, c.$1, c.$2),
      ],
    (final c?, null) => [
        for (final s in b.segments) ...segmentCircleIntersections(s.$1, s.$2, c.$1, c.$2),
      ],
    (final c?, final d?) => circleCircleIntersections(c.$1, c.$2, d.$1, d.$2),
  };
  return [for (final p in found) if (_onArc(a, p) && _onArc(b, p)) p];
}

/// Centro e raio do círculo ou do arco; nulo para os outros objetos.
(Vec2, double)? _roundOf(Shape s) => switch (s) {
      CircleShape c => (c.center, c.radius),
      ArcShape a => (a.center, a.radius),
      _ => null,
    };

/// [p], que está no círculo do arco [s], cai no trecho desenhado. Verdadeiro
/// para os outros objetos.
bool _onArc(Shape s, Vec2 p) =>
    s is! ArcShape ||
    s.containsAngle(angleOf(s.center, p)) ||
    p.distanceTo(s.startPoint) < 1e-6 ||
    p.distanceTo(s.endPoint) < 1e-6;

/// Menor medida, em mm, que um objeto pode ter.
const minShapeSize = 1e-6;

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

  /// Cópia com o mesmo id, levada pela transformação [t].
  Shape transformed(Transform2D t);

  /// Move a alça [index] para [to]. Alças que não mudam a forma por si só
  /// (como o ponto médio da linha) devolvem o próprio objeto.
  Shape moveHandle(int index, Vec2 to);

  Shape copyWith({int? layer, ShapeStyle? style});

  Shape onLayer(int layer) => copyWith(layer: layer);
  Shape withStyle(ShapeStyle style) => copyWith(style: style);

  /// Sem comprimento, largura, altura ou raio: não aparece no desenho.
  bool get isDegenerate => switch (this) {
        LineShape s => s.length <= minShapeSize,
        RectShape s => s.width <= minShapeSize || s.height <= minShapeSize,
        CircleShape s => s.radius <= minShapeSize,
        ArcShape s => s.radius <= minShapeSize,
        _ => false,
      };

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
          angle: (json['rot'] as num?)?.toDouble() ?? 0,
        );
      case 'circle':
        return CircleShape(
          id: id,
          layer: layer,
          style: style,
          center: Vec2.fromJson(json['c']),
          radius: (json['r'] as num).toDouble(),
        );
      case 'arc':
        return ArcShape(
          id: id,
          layer: layer,
          style: style,
          center: Vec2.fromJson(json['c']),
          radius: (json['r'] as num).toDouble(),
          start: (json['a0'] as num).toDouble(),
          end: (json['a1'] as num).toDouble(),
        );
      case 'poly':
        return PolylineShape(
          id: id,
          layer: layer,
          style: style,
          points: [for (final p in json['pts'] as List) Vec2.fromJson(p)],
          closed: json['closed'] as bool? ?? false,
        );
      case 'free':
        return FreehandShape(
          id: id,
          layer: layer,
          style: style,
          points: [for (final p in json['pts'] as List) Vec2.fromJson(p)],
          pressures: json['pr'] == null
              ? null
              : [for (final v in json['pr'] as List) (v as num).toDouble()],
        );
      case 'dim':
        return DimensionShape(
          id: id,
          layer: layer,
          style: style,
          dimKind: DimKind.fromName(json['dk'] as String?),
          p1: Vec2.fromJson(json['p1']),
          p2: Vec2.fromJson(json['p2']),
          p3: json['p3'] == null ? null : Vec2.fromJson(json['p3']),
          place: Vec2.fromJson(json['pl']),
          text: json['txt'] as String?,
          decimals: (json['dec'] as num?)?.toInt() ?? 1,
          textSize: (json['ts'] as num?)?.toDouble() ?? 13,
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
  Shape transformed(Transform2D t) => withPoints(t.apply(a), t.apply(b));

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
    this.angle = 0,
  });

  /// Cria um retângulo normalizado a partir de dois cantos opostos, girado
  /// por [angle] (os cantos são lidos nesse sistema girado).
  factory RectShape.fromCorners({
    required String id,
    required int layer,
    ShapeStyle style = const ShapeStyle(),
    required Vec2 p,
    required Vec2 q,
    double angle = 0,
  }) {
    final lp = rotateVec(p, -angle);
    final lq = rotateVec(q, -angle);
    return RectShape(
      id: id,
      layer: layer,
      style: style,
      origin: rotateVec(Vec2(math.min(lp.x, lq.x), math.min(lp.y, lq.y)), angle),
      width: (lp.x - lq.x).abs(),
      height: (lp.y - lq.y).abs(),
      angle: angle,
    );
  }

  /// Canto "superior esquerdo" no sistema do próprio retângulo.
  final Vec2 origin;
  final double width;
  final double height;

  /// Giro em radianos, anti-horário na tela, em torno de [origin].
  final double angle;

  bool get isRotated => angle.abs() > 1e-12;

  /// Ângulo em graus, de -180 a 180, anti-horário na tela.
  double get angleDegrees {
    var d = angle * 180 / math.pi;
    d = (d + 180) % 360;
    if (d < 0) d += 360;
    return d - 180;
  }

  RectShape copyRect({Vec2? origin, double? width, double? height, double? angle}) => RectShape(
        id: id,
        layer: layer,
        style: style,
        origin: origin ?? this.origin,
        width: width ?? this.width,
        height: height ?? this.height,
        angle: angle ?? this.angle,
      );

  /// Ponto ([x], [y]) no sistema do retângulo, levado para o desenho.
  Vec2 local(double x, double y) => origin + rotateVec(Vec2(x, y), angle);

  @override
  String get kind => 'rect';

  @override
  BBox get bounds {
    if (!isRotated) return BBox(origin.x, origin.y, width, height);
    final c = corners;
    var minX = c.first.x, maxX = c.first.x, minY = c.first.y, maxY = c.first.y;
    for (final p in c) {
      minX = math.min(minX, p.x);
      maxX = math.max(maxX, p.x);
      minY = math.min(minY, p.y);
      maxY = math.max(maxY, p.y);
    }
    return BBox(minX, minY, maxX - minX, maxY - minY);
  }

  List<Vec2> get corners => [
        origin,
        local(width, 0),
        local(width, height),
        local(0, height),
      ];

  Vec2 get center => local(width / 2, height / 2);

  @override
  List<Vec2> get endpoints => corners;

  @override
  List<Vec2> get midpoints {
    final c = corners;
    return [for (var i = 0; i < 4; i++) Vec2((c[i].x + c[(i + 1) % 4].x) / 2, (c[i].y + c[(i + 1) % 4].y) / 2)];
  }

  @override
  List<Vec2> get centers => [center];

  @override
  List<Segment> get segments {
    final c = corners;
    return [for (var i = 0; i < 4; i++) (c[i], c[(i + 1) % 4])];
  }

  @override
  List<Vec2> get handles => corners;

  @override
  Shape translated(Vec2 d) => copyRect(origin: origin + d);

  @override
  Shape transformed(Transform2D t) {
    final a = t.mapAngle(angle);
    final w = width * t.scale;
    final h = height * t.scale;
    var o = t.apply(origin);
    // No espelho, o lado que era "para baixo" passa a ser "para cima".
    if (t.flips) o = o - rotateVec(Vec2(0, h), a);
    return copyRect(origin: o, width: w, height: h, angle: a);
  }

  @override
  Shape moveHandle(int index, Vec2 to) {
    if (index < 0 || index > 3) return this;
    final opposite = corners[(index + 2) % 4];
    return RectShape.fromCorners(
        id: id, layer: layer, style: style, p: to, q: opposite, angle: angle);
  }

  @override
  Shape copyWith({int? layer, ShapeStyle? style}) => RectShape(
        id: id,
        layer: layer ?? this.layer,
        style: style ?? this.style,
        origin: origin,
        width: width,
        height: height,
        angle: angle,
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
        if (isRotated) 'rot': angle,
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
  Shape transformed(Transform2D t) => CircleShape(
      id: id, layer: layer, style: style, center: t.apply(center), radius: radius * t.scale);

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

const _twoPi = 2 * math.pi;

/// Normaliza um ângulo para [0, 2π).
double normalizeAngle(double a) {
  var r = a % _twoPi;
  if (r < 0) r += _twoPi;
  return r >= _twoPi ? 0 : r;
}

/// Ângulo (radianos, anti-horário na tela, 0 = direita) de [p] visto de [c].
double angleOf(Vec2 c, Vec2 p) => math.atan2(-(p.y - c.y), p.x - c.x);

/// Ponto do círculo de centro [c] e raio [r] no ângulo [t] (anti-horário na tela).
Vec2 pointOnCircle(Vec2 c, double r, double t) =>
    Vec2(c.x + r * math.cos(t), c.y - r * math.sin(t));

List<Segment> _arcChords(Vec2 c, double r, double start, double sweep) {
  final n = math.max(2, (sweep / (math.pi / 60)).ceil());
  final out = <Segment>[];
  var prev = pointOnCircle(c, r, start);
  for (var i = 1; i <= n; i++) {
    final next = pointOnCircle(c, r, start + sweep * i / n);
    out.add((prev, next));
    prev = next;
  }
  return out;
}

/// Arco de círculo, sempre percorrido do ângulo [start] ao [end] no sentido
/// anti-horário (ângulos em radianos, 0 = direita, anti-horário na tela).
class ArcShape extends Shape {
  const ArcShape({
    required super.id,
    required super.layer,
    super.style,
    required this.center,
    required this.radius,
    required this.start,
    required this.end,
  });

  final Vec2 center;
  final double radius;
  final double start;
  final double end;

  /// Arco que passa por [p1], [pm] e [p2] (nessa ordem). Null se os três
  /// pontos estiverem alinhados.
  static ArcShape? throughPoints({
    required String id,
    required int layer,
    ShapeStyle style = const ShapeStyle(),
    required Vec2 p1,
    required Vec2 pm,
    required Vec2 p2,
  }) {
    final d = 2 * (p1.x * (pm.y - p2.y) + pm.x * (p2.y - p1.y) + p2.x * (p1.y - pm.y));
    if (d.abs() < 1e-9) return null;
    final a2 = p1.x * p1.x + p1.y * p1.y;
    final b2 = pm.x * pm.x + pm.y * pm.y;
    final c2 = p2.x * p2.x + p2.y * p2.y;
    final ux = (a2 * (pm.y - p2.y) + b2 * (p2.y - p1.y) + c2 * (p1.y - pm.y)) / d;
    final uy = (a2 * (p2.x - pm.x) + b2 * (p1.x - p2.x) + c2 * (pm.x - p1.x)) / d;
    final center = Vec2(ux, uy);
    final radius = center.distanceTo(p1);
    if (radius.isNaN || radius.isInfinite || radius < 1e-9) return null;
    final t1 = angleOf(center, p1);
    final tm = angleOf(center, pm);
    final t2 = angleOf(center, p2);
    final ccw = normalizeAngle(tm - t1) < normalizeAngle(t2 - t1);
    return ArcShape(
      id: id,
      layer: layer,
      style: style,
      center: center,
      radius: radius,
      start: normalizeAngle(ccw ? t1 : t2),
      end: normalizeAngle(ccw ? t2 : t1),
    );
  }

  /// Arco por centro, ponto inicial (define raio e ângulo inicial) e um ponto
  /// que define o ângulo final, no sentido anti-horário.
  static ArcShape? fromCenter({
    required String id,
    required int layer,
    ShapeStyle style = const ShapeStyle(),
    required Vec2 center,
    required Vec2 from,
    required Vec2 to,
  }) {
    final r = center.distanceTo(from);
    if (r < 1e-9 || center.distanceTo(to) < 1e-9) return null;
    return ArcShape(
      id: id,
      layer: layer,
      style: style,
      center: center,
      radius: r,
      start: normalizeAngle(angleOf(center, from)),
      end: normalizeAngle(angleOf(center, to)),
    );
  }

  /// Abertura do arco em radianos, de (0, 2π].
  double get sweep {
    var s = normalizeAngle(end - start);
    if (s < 1e-12) s = _twoPi;
    return s;
  }

  double get length => radius * sweep;

  Vec2 pointAt(double t) => pointOnCircle(center, radius, t);
  Vec2 get startPoint => pointAt(start);
  Vec2 get endPoint => pointAt(end);
  Vec2 get midPoint => pointAt(start + sweep / 2);

  /// O ângulo [t] está dentro do arco.
  bool containsAngle(double t) => normalizeAngle(t - start) <= sweep + 1e-9;

  ArcShape withParams({Vec2? center, double? radius, double? start, double? end}) => ArcShape(
        id: id,
        layer: layer,
        style: style,
        center: center ?? this.center,
        radius: radius ?? this.radius,
        start: start ?? this.start,
        end: end ?? this.end,
      );

  @override
  String get kind => 'arc';

  @override
  BBox get bounds {
    final pts = <Vec2>[startPoint, endPoint];
    for (var i = 0; i < 4; i++) {
      final t = i * math.pi / 2;
      if (containsAngle(t)) pts.add(pointAt(t));
    }
    var minX = pts.first.x, maxX = pts.first.x, minY = pts.first.y, maxY = pts.first.y;
    for (final p in pts) {
      minX = math.min(minX, p.x);
      maxX = math.max(maxX, p.x);
      minY = math.min(minY, p.y);
      maxY = math.max(maxY, p.y);
    }
    return BBox(minX, minY, maxX - minX, maxY - minY);
  }

  @override
  List<Vec2> get endpoints => [startPoint, endPoint];

  @override
  List<Vec2> get midpoints => [midPoint];

  @override
  List<Vec2> get centers => [center];

  @override
  List<Segment> get segments => _arcChords(center, radius, start, sweep);

  /// Início, fim e meio do arco: arrastar um deles refaz o arco por 3 pontos.
  @override
  List<Vec2> get handles => [startPoint, endPoint, midPoint];

  @override
  Shape translated(Vec2 d) => withParams(center: center + d);

  @override
  Shape transformed(Transform2D t) => withParams(
        center: t.apply(center),
        radius: radius * t.scale,
        // O espelho inverte o sentido: o fim vira o início.
        start: normalizeAngle(t.mapAngle(t.flips ? end : start)),
        end: normalizeAngle(t.mapAngle(t.flips ? start : end)),
      );

  @override
  Shape moveHandle(int index, Vec2 to) {
    final s = startPoint, e = endPoint, m = midPoint;
    final ArcShape? result = switch (index) {
      0 => throughPoints(id: id, layer: layer, style: style, p1: to, pm: m, p2: e),
      1 => throughPoints(id: id, layer: layer, style: style, p1: s, pm: m, p2: to),
      2 => throughPoints(id: id, layer: layer, style: style, p1: s, pm: to, p2: e),
      _ => null,
    };
    return result ?? this;
  }

  @override
  Shape copyWith({int? layer, ShapeStyle? style}) => ArcShape(
        id: id,
        layer: layer ?? this.layer,
        style: style ?? this.style,
        center: center,
        radius: radius,
        start: start,
        end: end,
      );

  @override
  bool hitTest(Vec2 p, double tolerance) {
    if ((p.distanceTo(center) - radius).abs() > tolerance) {
      return false;
    }
    if (containsAngle(angleOf(center, p))) return true;
    return p.distanceTo(startPoint) <= tolerance || p.distanceTo(endPoint) <= tolerance;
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
        'type': 'arc',
        'id': id,
        'layer': layer,
        ...style.toJson(),
        'c': center.toJson(),
        'r': radius,
        'a0': start,
        'a1': end,
      };
}

/// Sequência de segmentos ligados, aberta ou fechada.
class PolylineShape extends Shape {
  const PolylineShape({
    required super.id,
    required super.layer,
    super.style,
    required this.points,
    this.closed = false,
  });

  final List<Vec2> points;
  final bool closed;

  int get vertexCount => points.length;
  int get segmentCount => closed ? points.length : math.max(points.length - 1, 0);

  Vec2 _end(int i) => points[(i + 1) % points.length];

  double get length {
    var sum = 0.0;
    for (var i = 0; i < segmentCount; i++) {
      sum += points[i].distanceTo(_end(i));
    }
    return sum;
  }

  /// Menor número de vértices que a polilinha pode ter.
  int get minVertices => closed ? 3 : 2;

  PolylineShape withPoints(List<Vec2> pts, {bool? closed}) => PolylineShape(
        id: id,
        layer: layer,
        style: style,
        points: List.unmodifiable(pts),
        closed: closed ?? this.closed,
      );

  /// Insere um vértice em [p], no segmento [segment] (entre os vértices
  /// [segment] e [segment] + 1).
  PolylineShape withVertexInserted(int segment, Vec2 p) {
    final pts = List<Vec2>.of(points)..insert(segment + 1, p);
    return withPoints(pts);
  }

  /// Sem o vértice [index], ou null se sobrariam vértices de menos.
  PolylineShape? withoutVertex(int index) {
    if (points.length <= minVertices || index < 0 || index >= points.length) return null;
    return withPoints(List<Vec2>.of(points)..removeAt(index));
  }

  @override
  String get kind => 'poly';

  @override
  BBox get bounds {
    var minX = points.first.x, maxX = points.first.x, minY = points.first.y, maxY = points.first.y;
    for (final p in points) {
      minX = math.min(minX, p.x);
      maxX = math.max(maxX, p.x);
      minY = math.min(minY, p.y);
      maxY = math.max(maxY, p.y);
    }
    return BBox(minX, minY, maxX - minX, maxY - minY);
  }

  @override
  List<Vec2> get endpoints => points;

  @override
  List<Vec2> get midpoints => [
        for (var i = 0; i < segmentCount; i++)
          Vec2((points[i].x + _end(i).x) / 2, (points[i].y + _end(i).y) / 2),
      ];

  @override
  List<Vec2> get centers => const [];

  @override
  List<Segment> get segments => [for (var i = 0; i < segmentCount; i++) (points[i], _end(i))];

  /// Vértices (0..n-1) e, depois, os pontos médios dos segmentos (n..).
  @override
  List<Vec2> get handles => [...points, ...midpoints];

  @override
  Shape translated(Vec2 d) => withPoints([for (final p in points) p + d]);

  @override
  Shape transformed(Transform2D t) => withPoints([for (final p in points) t.apply(p)]);

  @override
  Shape moveHandle(int index, Vec2 to) {
    if (index < 0 || index >= points.length) return this;
    return withPoints(List<Vec2>.of(points)..[index] = to);
  }

  @override
  Shape copyWith({int? layer, ShapeStyle? style}) => PolylineShape(
        id: id,
        layer: layer ?? this.layer,
        style: style ?? this.style,
        points: points,
        closed: closed,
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
        'type': 'poly',
        'id': id,
        'layer': layer,
        ...style.toJson(),
        'pts': [for (final p in points) p.toJson()],
        'closed': closed,
      };
}

/// Traço à mão livre (pincel): uma sequência de pontos já suavizada.
///
/// [pressures] (opcional, um valor de 0 a 1 por ponto) vem de canetas com
/// sensibilidade à pressão e varia a espessura ao longo do traço. Para não
/// pesar na captura e nos cálculos, só as pontas contam como pontos de
/// captura e o traço não tem segmentos nem alças.
class FreehandShape extends Shape {
  const FreehandShape({
    required super.id,
    required super.layer,
    super.style,
    required this.points,
    this.pressures,
  });

  final List<Vec2> points;
  final List<double>? pressures;

  /// Multiplicador da espessura para uma pressão [p] (0 a 1).
  static double widthFactor(double p) => 0.3 + 1.2 * p.clamp(0.0, 1.0);

  /// Multiplicador de espessura do ponto [i] (1 sem pressão).
  double factorAt(int i) {
    final pr = pressures;
    return pr == null || i >= pr.length ? 1.0 : widthFactor(pr[i]);
  }

  double get length {
    var sum = 0.0;
    for (var i = 0; i + 1 < points.length; i++) {
      sum += points[i].distanceTo(points[i + 1]);
    }
    return sum;
  }

  @override
  String get kind => 'free';

  @override
  BBox get bounds {
    var minX = points.first.x, maxX = points.first.x, minY = points.first.y, maxY = points.first.y;
    for (final p in points) {
      minX = math.min(minX, p.x);
      maxX = math.max(maxX, p.x);
      minY = math.min(minY, p.y);
      maxY = math.max(maxY, p.y);
    }
    return BBox(minX, minY, maxX - minX, maxY - minY);
  }

  @override
  List<Vec2> get endpoints => points.length < 2 ? points : [points.first, points.last];

  @override
  List<Vec2> get midpoints => const [];

  @override
  List<Vec2> get centers => const [];

  @override
  List<Segment> get segments => const [];

  @override
  List<Vec2> get handles => const [];

  @override
  Shape translated(Vec2 d) => FreehandShape(
        id: id,
        layer: layer,
        style: style,
        points: [for (final p in points) p + d],
        pressures: pressures,
      );

  @override
  Shape transformed(Transform2D t) => FreehandShape(
        id: id,
        layer: layer,
        style: style,
        points: [for (final p in points) t.apply(p)],
        pressures: pressures,
      );

  @override
  Shape moveHandle(int index, Vec2 to) => this;

  @override
  Shape copyWith({int? layer, ShapeStyle? style}) => FreehandShape(
        id: id,
        layer: layer ?? this.layer,
        style: style ?? this.style,
        points: points,
        pressures: pressures,
      );

  @override
  bool hitTest(Vec2 p, double tolerance) {
    if (points.length == 1) return p.distanceTo(points.first) <= tolerance;
    for (var i = 0; i + 1 < points.length; i++) {
      if (distanceToSegment(p, points[i], points[i + 1]) <= tolerance) return true;
    }
    return false;
  }

  @override
  bool touchesBox(BBox box) {
    if (points.length == 1) return box.contains(points.first);
    for (var i = 0; i + 1 < points.length; i++) {
      if (segmentIntersectsBox(points[i], points[i + 1], box)) return true;
    }
    return false;
  }

  @override
  Map<String, dynamic> toJson() => {
        'type': 'free',
        'id': id,
        'layer': layer,
        ...style.toJson(),
        'pts': [for (final p in points) p.toJson()],
        if (pressures != null) 'pr': [for (final v in pressures!) (v * 100).round() / 100],
      };
}

/// Tipos de cota.
enum DimKind {
  aligned,
  horizontal,
  vertical,
  radius,
  diameter,
  angular;

  static DimKind fromName(String? name) =>
      DimKind.values.firstWhere((k) => k.name == name, orElse: () => DimKind.aligned);
}

/// Ponta de seta: [tip] é a ponta e [dir] a direção para onde ela aponta.
class DimArrow {
  const DimArrow(this.tip, this.dir);
  final Vec2 tip;
  final Vec2 dir;
}

/// Arco da cota angular.
class DimArc {
  const DimArc(this.center, this.radius, this.start, this.sweep);
  final Vec2 center;
  final double radius;
  final double start;
  final double sweep;
}

/// Desenho calculado de uma cota (tudo em mm, exceto os deslocamentos do texto,
/// que a tela aplica em pixels).
class DimGeometry {
  const DimGeometry({
    required this.lines,
    required this.arrows,
    required this.textAt,
    required this.textAngle,
    required this.textShift,
    this.arc,
  });

  final List<Segment> lines;
  final List<DimArrow> arrows;
  final Vec2 textAt;

  /// Rotação do texto na tela, em radianos (horário, y para baixo).
  final double textAngle;

  /// Direção (unitária, na tela) para afastar o texto da linha.
  final Vec2 textShift;
  final DimArc? arc;
}

/// Ângulo de leitura: mantém o texto de cabeça para cima.
double _readableAngle(double ang) {
  var a = ang;
  if (a >= math.pi / 2 - 1e-9) a -= math.pi;
  if (a < -math.pi / 2 - 1e-9) a += math.pi;
  return a;
}

Segment? _extension(Vec2 from, Vec2 to) {
  final d = to - from;
  final len = d.length;
  if (len < 1e-9) return null;
  return (from, to + d * (0.1));
}

/// Cota. Objeto independente: guarda os pontos medidos e não acompanha o
/// objeto medido se ele for movido depois.
///
/// - alinhada/horizontal/vertical: [p1], [p2] medidos e [place] define onde
///   passa a linha de cota;
/// - raio/diâmetro: [p1] é o centro e [p2] um ponto do círculo;
/// - angular: [p1] é o vértice, [p2] e [p3] pontos sobre os dois lados e
///   [place] define o raio do arco (e qual dos dois ângulos é medido).
class DimensionShape extends Shape {
  const DimensionShape({
    required super.id,
    required super.layer,
    super.style,
    required this.dimKind,
    required this.p1,
    required this.p2,
    this.p3,
    required this.place,
    this.text,
    this.decimals = 1,
    this.textSize = 13,
  });

  final DimKind dimKind;
  final Vec2 p1;
  final Vec2 p2;
  final Vec2? p3;
  final Vec2 place;

  /// Texto digitado pelo usuário; nulo = valor medido.
  final String? text;
  final int decimals;

  /// Tamanho do texto em pixels.
  final double textSize;

  DimensionShape copyDim({
    DimKind? dimKind,
    Vec2? p1,
    Vec2? p2,
    Vec2? p3,
    Vec2? place,
    String? text,
    bool clearText = false,
    int? decimals,
    double? textSize,
  }) =>
      DimensionShape(
        id: id,
        layer: layer,
        style: style,
        dimKind: dimKind ?? this.dimKind,
        p1: p1 ?? this.p1,
        p2: p2 ?? this.p2,
        p3: p3 ?? this.p3,
        place: place ?? this.place,
        text: clearText ? null : (text ?? this.text),
        decimals: decimals ?? this.decimals,
        textSize: textSize ?? this.textSize,
      );

  bool get isAngle => dimKind == DimKind.angular;
  bool get isLinear =>
      dimKind == DimKind.aligned || dimKind == DimKind.horizontal || dimKind == DimKind.vertical;

  /// Valor medido: mm (comprimentos) ou graus (cota angular).
  double get value => switch (dimKind) {
        DimKind.aligned => p1.distanceTo(p2),
        DimKind.horizontal => (p2.x - p1.x).abs(),
        DimKind.vertical => (p2.y - p1.y).abs(),
        DimKind.radius => p1.distanceTo(p2),
        DimKind.diameter => 2 * p1.distanceTo(p2),
        DimKind.angular => _angular().sweep * 180 / math.pi,
      };

  /// Distância (mm) da linha de cota aos pontos medidos, nas cotas lineares.
  double get offsetDistance {
    switch (dimKind) {
      case DimKind.horizontal:
        return (place.y - p1.y).abs();
      case DimKind.vertical:
        return (place.x - p1.x).abs();
      case DimKind.aligned:
        final u = (p2 - p1).unit;
        return ((place - p1).dot(Vec2(-u.y, u.x))).abs();
      default:
        return 0;
    }
  }

  /// Cota com a linha de cota a [distance] mm dos pontos medidos (mesmo lado).
  DimensionShape withOffsetDistance(double distance) {
    final v = distance < 0 ? 0.0 : distance;
    switch (dimKind) {
      case DimKind.horizontal:
        final sign = place.y >= p1.y ? 1.0 : -1.0;
        return copyDim(place: Vec2(place.x, p1.y + sign * v));
      case DimKind.vertical:
        final sign = place.x >= p1.x ? 1.0 : -1.0;
        return copyDim(place: Vec2(p1.x + sign * v, place.y));
      case DimKind.aligned:
        final u = (p2 - p1).unit;
        final n = Vec2(-u.y, u.x);
        final off = (place - p1).dot(n);
        final sign = off >= 0 ? 1.0 : -1.0;
        return copyDim(place: place + n * (sign * v - off));
      default:
        return this;
    }
  }

  /// Texto da cota. [fmt] formata um número com N casas; [fromMm] converte
  /// mm para a unidade do desenho.
  String label(String Function(double value, int decimals) fmt, double Function(double) fromMm) {
    final custom = text;
    if (custom != null && custom.trim().isNotEmpty) return custom;
    return switch (dimKind) {
      DimKind.radius => 'R${fmt(fromMm(value), decimals)}',
      DimKind.diameter => 'Ø${fmt(fromMm(value), decimals)}',
      DimKind.angular => '${fmt(value, decimals)}°',
      _ => fmt(fromMm(value), decimals),
    };
  }

  DimArc _angular() {
    final v = p1;
    final q3 = p3 ?? p2;
    final a2 = angleOf(v, p2);
    final a3 = angleOf(v, q3);
    final ap = angleOf(v, place);
    final d = normalizeAngle(a3 - a2);
    var radius = place.distanceTo(v);
    if (radius < 1e-9) radius = math.max(v.distanceTo(p2), 1);
    if (normalizeAngle(ap - a2) <= d) return DimArc(v, radius, a2, d);
    return DimArc(v, radius, a3, _twoPi - d);
  }

  DimGeometry get geometry {
    switch (dimKind) {
      case DimKind.aligned || DimKind.horizontal || DimKind.vertical:
        final Vec2 a;
        final Vec2 b;
        if (dimKind == DimKind.aligned) {
          final u = (p2 - p1).unit;
          final n = Vec2(-u.y, u.x);
          final off = (place - p1).dot(n);
          a = p1 + n * off;
          b = p2 + n * off;
        } else if (dimKind == DimKind.horizontal) {
          a = Vec2(p1.x, place.y);
          b = Vec2(p2.x, place.y);
        } else {
          a = Vec2(place.x, p1.y);
          b = Vec2(place.x, p2.y);
        }
        final lines = <Segment>[];
        final e1 = _extension(p1, a);
        final e2 = _extension(p2, b);
        if (e1 != null) lines.add(e1);
        if (e2 != null) lines.add(e2);
        lines.add((a, b));
        final ab = b - a;
        final len = ab.length;
        final u = ab.unit;
        final ang = _readableAngle(len < 1e-9 ? 0 : math.atan2(ab.y, ab.x));
        return DimGeometry(
          lines: lines,
          arrows: len < 1e-9 ? const [] : [DimArrow(a, u * -1), DimArrow(b, u)],
          textAt: Vec2((a.x + b.x) / 2, (a.y + b.y) / 2),
          textAngle: ang,
          textShift: Vec2(math.sin(ang), -math.cos(ang)),
        );
      case DimKind.radius:
        final u = (p2 - p1).unit;
        final ang = _readableAngle(math.atan2(u.y, u.x));
        return DimGeometry(
          lines: [(p1, p2)],
          arrows: [DimArrow(p2, u)],
          textAt: Vec2((p1.x + p2.x) / 2, (p1.y + p2.y) / 2),
          textAngle: ang,
          textShift: Vec2(math.sin(ang), -math.cos(ang)),
        );
      case DimKind.diameter:
        final u = (p2 - p1).unit;
        final q = p1 * 2 - p2;
        final ang = _readableAngle(math.atan2(u.y, u.x));
        return DimGeometry(
          lines: [(q, p2)],
          arrows: [DimArrow(p2, u), DimArrow(q, u * -1)],
          textAt: p1,
          textAngle: ang,
          textShift: Vec2(math.sin(ang), -math.cos(ang)),
        );
      case DimKind.angular:
        final arc = _angular();
        final v = arc.center;
        final q3 = p3 ?? p2;
        final startPt = pointOnCircle(v, arc.radius, arc.start);
        final endPt = pointOnCircle(v, arc.radius, arc.start + arc.sweep);
        final a2 = angleOf(v, p2);
        // O ponto de cada lado que corresponde ao início do arco.
        final startsAtP2 = normalizeAngle(a2 - arc.start).abs() < 1e-6 ||
            (normalizeAngle(a2 - arc.start) - _twoPi).abs() < 1e-6;
        final sideStart = startsAtP2 ? p2 : q3;
        final sideEnd = startsAtP2 ? q3 : p2;
        final lines = <Segment>[
          ..._arcChords(v, arc.radius, arc.start, arc.sweep),
        ];
        if (v.distanceTo(sideStart) < arc.radius) lines.add((sideStart, startPt));
        if (v.distanceTo(sideEnd) < arc.radius) lines.add((sideEnd, endPt));
        final tStart = Vec2(-math.sin(arc.start), -math.cos(arc.start));
        final endAngle = arc.start + arc.sweep;
        final tEnd = Vec2(-math.sin(endAngle), -math.cos(endAngle));
        final mid = arc.start + arc.sweep / 2;
        return DimGeometry(
          lines: lines,
          arrows: [DimArrow(startPt, tStart * -1), DimArrow(endPt, tEnd)],
          textAt: pointOnCircle(v, arc.radius, mid),
          textAngle: 0,
          textShift: Vec2(math.cos(mid), -math.sin(mid)),
          arc: arc,
        );
    }
  }

  @override
  String get kind => 'dim';

  @override
  BBox get bounds {
    final g = geometry;
    final pts = <Vec2>[g.textAt];
    for (final s in g.lines) {
      pts
        ..add(s.$1)
        ..add(s.$2);
    }
    var minX = pts.first.x, maxX = pts.first.x, minY = pts.first.y, maxY = pts.first.y;
    for (final p in pts) {
      minX = math.min(minX, p.x);
      maxX = math.max(maxX, p.x);
      minY = math.min(minY, p.y);
      maxY = math.max(maxY, p.y);
    }
    return BBox(minX, minY, maxX - minX, maxY - minY);
  }

  // Cotas não participam da captura (snap).
  @override
  List<Vec2> get endpoints => const [];

  @override
  List<Vec2> get midpoints => const [];

  @override
  List<Vec2> get centers => const [];

  @override
  List<Segment> get segments => geometry.lines;

  @override
  List<Vec2> get handles => switch (dimKind) {
        DimKind.radius || DimKind.diameter => [p2],
        DimKind.angular => [p1, p2, p3 ?? p2, place],
        _ => [p1, p2, place],
      };

  @override
  Shape transformed(Transform2D t) {
    var kind = dimKind;
    var q2 = p2;
    if (kind == DimKind.horizontal || kind == DimKind.vertical) {
      // A cota horizontal mede ao longo de X; a vertical, ao longo de Y.
      final axis = kind == DimKind.horizontal ? 0.0 : math.pi / 2;
      final turned = normalizeAngle(t.mapAngle(axis)) % math.pi;
      bool near(double a) => (turned - a).abs() < 1e-9 || (turned - a - math.pi).abs() < 1e-9;
      if (near(0)) {
        kind = DimKind.horizontal;
      } else if (near(math.pi / 2)) {
        kind = DimKind.vertical;
      } else {
        // Fora dos eixos, vira cota alinhada com a mesma medida.
        q2 = dimKind == DimKind.horizontal ? Vec2(p2.x, p1.y) : Vec2(p1.x, p2.y);
        kind = DimKind.aligned;
      }
    }
    return copyDim(
      dimKind: kind,
      p1: t.apply(p1),
      p2: t.apply(q2),
      p3: p3 == null ? null : t.apply(p3!),
      place: t.apply(place),
    );
  }

  @override
  Shape translated(Vec2 d) => copyDim(
        p1: p1 + d,
        p2: p2 + d,
        p3: p3 == null ? null : p3! + d,
        place: place + d,
      );

  @override
  Shape moveHandle(int index, Vec2 to) {
    switch (dimKind) {
      case DimKind.radius || DimKind.diameter:
        if (index != 0) return this;
        final r = p1.distanceTo(p2);
        final moved = p1 + (to - p1).unit * r;
        return copyDim(p2: moved, place: moved);
      case DimKind.angular:
        return switch (index) {
          0 => copyDim(p1: to),
          1 => copyDim(p2: to),
          2 => copyDim(p3: to),
          3 => copyDim(place: to),
          _ => this,
        };
      default:
        return switch (index) {
          0 => copyDim(p1: to),
          1 => copyDim(p2: to),
          2 => copyDim(place: to),
          _ => this,
        };
    }
  }

  @override
  Shape copyWith({int? layer, ShapeStyle? style}) => DimensionShape(
        id: id,
        layer: layer ?? this.layer,
        style: style ?? this.style,
        dimKind: dimKind,
        p1: p1,
        p2: p2,
        p3: p3,
        place: place,
        text: text,
        decimals: decimals,
        textSize: textSize,
      );

  @override
  bool hitTest(Vec2 p, double tolerance) {
    final g = geometry;
    if (p.distanceTo(g.textAt) <= tolerance * 3) return true;
    for (final s in g.lines) {
      if (distanceToSegment(p, s.$1, s.$2) <= tolerance) return true;
    }
    return false;
  }

  @override
  bool touchesBox(BBox box) {
    if (box.contains(geometry.textAt)) return true;
    for (final s in geometry.lines) {
      if (segmentIntersectsBox(s.$1, s.$2, box)) return true;
    }
    return false;
  }

  @override
  Map<String, dynamic> toJson() => {
        'type': 'dim',
        'id': id,
        'layer': layer,
        ...style.toJson(),
        'dk': dimKind.name,
        'p1': p1.toJson(),
        'p2': p2.toJson(),
        if (p3 != null) 'p3': p3!.toJson(),
        'pl': place.toJson(),
        if (text != null) 'txt': text,
        'dec': decimals,
        'ts': textSize,
      };
}

int _idCounter = 0;

/// Identificador único simples para objetos e desenhos.
String newId() =>
    '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${(_idCounter++).toRadixString(36)}';
