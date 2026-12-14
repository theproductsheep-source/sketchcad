import 'dart:math' as math;

import 'geometry.dart';

/// Tipo de perspectiva da grade-guia.
enum PerspectiveMode {
  onePoint,
  twoPoint;

  static PerspectiveMode fromName(String? name) =>
      PerspectiveMode.values.firstWhere((m) => m.name == name, orElse: () => PerspectiveMode.twoPoint);
}

/// A que plano da grade uma linha pertence (define a cor).
enum PerspectivePlane { left, right, floor, front, depth, horizon }

/// Uma linha-guia da grade.
class GuideLine {
  const GuideLine(this.a, this.b, this.plane);

  final Vec2 a;
  final Vec2 b;
  final PerspectivePlane plane;

  Segment get segment => (a, b);
}

/// Alças que o usuário arrasta para ajustar a grade.
enum PerspectiveHandle { horizon, vpLeft, vpRight, top, bottom }

/// Grade de perspectiva usada só como guia: ela não vira objeto do desenho,
/// mas serve de apoio e de captura (snap) para desenhar em perspectiva.
///
/// Tudo em milímetros, Y para baixo. Os pontos de fuga ficam sempre na linha
/// do horizonte.
///
/// - 2 pontos: uma aresta vertical (em [cornerX], de [top] a [bottom]) e
///   dois planos que fogem para [vpLeft] e [vpRight], mais o piso;
/// - 1 ponto: um retângulo de frente ([cornerX], [top], [width], [bottom])
///   e as linhas que fogem para [vpLeft].
class PerspectiveGrid {
  const PerspectiveGrid({
    this.mode = PerspectiveMode.twoPoint,
    required this.horizonY,
    required this.vpLeft,
    required this.vpRight,
    required this.cornerX,
    required this.top,
    required this.bottom,
    this.width = 0,
    this.density = 8,
    this.showLeft = true,
    this.showRight = true,
    this.showFloor = true,
    this.showHorizon = true,
    this.visible = true,
    this.lockDirections = false,
  });

  /// Grade inicial que cabe numa área da tela [view] (em mm).
  factory PerspectiveGrid.fitting(BBox view, {PerspectiveMode mode = PerspectiveMode.twoPoint}) {
    final h = view.y + view.height * 0.42;
    return PerspectiveGrid(
      mode: mode,
      horizonY: h,
      vpLeft: view.x - view.width * 0.2,
      vpRight: view.right + view.width * 0.2,
      cornerX: mode == PerspectiveMode.twoPoint ? view.center.x : view.x + view.width * 0.3,
      top: view.y + view.height * 0.18,
      bottom: view.y + view.height * 0.82,
      width: view.width * 0.4,
    );
  }

  final PerspectiveMode mode;
  final double horizonY;
  final double vpLeft;
  final double vpRight;
  final double cornerX;
  final double top;
  final double bottom;

  /// Largura do retângulo da frente (só na perspectiva de 1 ponto).
  final double width;

  /// Divisões da grade (2 a 24).
  final int density;
  final bool showLeft;
  final bool showRight;
  final bool showFloor;
  final bool showHorizon;
  final bool visible;

  /// Trava o desenho nas direções de fuga (como o Orto, mas em perspectiva).
  final bool lockDirections;

  static const minDensity = 2;
  static const maxDensity = 24;

  bool get isTwoPoint => mode == PerspectiveMode.twoPoint;

  Vec2 get vl => Vec2(vpLeft, horizonY);
  Vec2 get vr => Vec2(vpRight, horizonY);

  PerspectiveGrid copyWith({
    PerspectiveMode? mode,
    double? horizonY,
    double? vpLeft,
    double? vpRight,
    double? cornerX,
    double? top,
    double? bottom,
    double? width,
    int? density,
    bool? showLeft,
    bool? showRight,
    bool? showFloor,
    bool? showHorizon,
    bool? visible,
    bool? lockDirections,
  }) =>
      PerspectiveGrid(
        mode: mode ?? this.mode,
        horizonY: horizonY ?? this.horizonY,
        vpLeft: vpLeft ?? this.vpLeft,
        vpRight: vpRight ?? this.vpRight,
        cornerX: cornerX ?? this.cornerX,
        top: top ?? this.top,
        bottom: bottom ?? this.bottom,
        width: width ?? this.width,
        density: (density ?? this.density).clamp(minDensity, maxDensity).toInt(),
        showLeft: showLeft ?? this.showLeft,
        showRight: showRight ?? this.showRight,
        showFloor: showFloor ?? this.showFloor,
        showHorizon: showHorizon ?? this.showHorizon,
        visible: visible ?? this.visible,
        lockDirections: lockDirections ?? this.lockDirections,
      );

  // ----------------------------------------------------------- geometria

  /// Quanto da distância até o ponto de fuga a grade percorre (0 a 1).
  static const reach = 0.62;

  /// Posições (0 a [reach]) das linhas de fuga: cada uma mais perto da
  /// anterior, como na perspectiva real.
  List<double> get depthSteps {
    double f(int j) {
      final k = j * 0.28;
      return k / (1 + k);
    }

    final m = f(density);
    return [for (var j = 0; j <= density; j++) f(j) / m * reach];
  }

  static Vec2 _toward(Vec2 vp, Vec2 p, double t) => Vec2(p.x + (vp.x - p.x) * t, p.y + (vp.y - p.y) * t);

  /// Linha de [p] até o ponto de fuga [vp], parando em [t].
  static Vec2 along(Vec2 vp, Vec2 p, double t) => _toward(vp, p, t);

  Vec2 get _topPoint => Vec2(cornerX, top);
  Vec2 get _bottomPoint => Vec2(cornerX, bottom);

  /// Y da linha horizontal [i] (0 a [density]) na aresta da frente.
  double _rowY(int i) => top + (bottom - top) * i / density;

  /// Todas as linhas da grade.
  List<GuideLine> lines() {
    if (!visible) return const [];
    final out = <GuideLine>[];
    if (showHorizon) {
      out.add(GuideLine(Vec2(vpLeft, horizonY), Vec2(vpRight, horizonY), PerspectivePlane.horizon));
    }
    final tt = depthSteps;
    if (isTwoPoint) {
      void wall(Vec2 vp, PerspectivePlane plane) {
        for (var j = 0; j <= density; j++) {
          out.add(GuideLine(_toward(vp, _topPoint, tt[j]), _toward(vp, _bottomPoint, tt[j]), plane));
        }
        for (var i = 0; i <= density; i++) {
          final p = Vec2(cornerX, _rowY(i));
          out.add(GuideLine(p, _toward(vp, p, tt[density]), plane));
        }
      }

      if (showLeft) wall(vl, PerspectivePlane.left);
      if (showRight) wall(vr, PerspectivePlane.right);
      if (showFloor) {
        final leftB = _toward(vl, _bottomPoint, tt[density]);
        final rightB = _toward(vr, _bottomPoint, tt[density]);
        for (var j = 0; j <= density; j++) {
          final p = _toward(vl, _bottomPoint, tt[j]);
          final end = infiniteLineIntersection((p, vr), (rightB, vl));
          if (end != null) out.add(GuideLine(p, end, PerspectivePlane.floor));
          final q = _toward(vr, _bottomPoint, tt[j]);
          final end2 = infiniteLineIntersection((q, vl), (leftB, vr));
          if (end2 != null) out.add(GuideLine(q, end2, PerspectivePlane.floor));
        }
      }
    } else {
      final left = cornerX;
      final right = cornerX + width;
      if (showLeft) {
        // Retângulo da frente.
        for (var i = 0; i <= density; i++) {
          final y = _rowY(i);
          out.add(GuideLine(Vec2(left, y), Vec2(right, y), PerspectivePlane.front));
          final x = left + width * i / density;
          out.add(GuideLine(Vec2(x, top), Vec2(x, bottom), PerspectivePlane.front));
        }
      }
      final vp = vl;
      if (showRight) {
        // Linhas que fogem do contorno para o ponto de fuga.
        for (var i = 0; i <= density; i++) {
          final x = left + width * i / density;
          final y = _rowY(i);
          for (final p in [Vec2(x, top), Vec2(x, bottom), Vec2(left, y), Vec2(right, y)]) {
            out.add(GuideLine(p, _toward(vp, p, tt[density]), PerspectivePlane.depth));
          }
        }
      }
      if (showFloor) {
        // "Anéis": o retângulo da frente em cada profundidade.
        for (var j = 1; j <= density; j++) {
          final c = [Vec2(left, top), Vec2(right, top), Vec2(right, bottom), Vec2(left, bottom)]
              .map((p) => _toward(vp, p, tt[j]))
              .toList();
          for (var k = 0; k < 4; k++) {
            out.add(GuideLine(c[k], c[(k + 1) % 4], PerspectivePlane.floor));
          }
        }
      }
    }
    return out;
  }

  /// Pontos de cruzamento da grade (para captura).
  List<Vec2> nodes() {
    if (!visible) return const [];
    final out = <Vec2>[];
    final tt = depthSteps;
    if (isTwoPoint) {
      void wall(Vec2 vp) {
        for (var i = 0; i <= density; i++) {
          final p = Vec2(cornerX, _rowY(i));
          for (var j = 0; j <= density; j++) {
            out.add(_toward(vp, p, tt[j]));
          }
        }
      }

      if (showLeft) wall(vl);
      if (showRight) wall(vr);
      if (showFloor) {
        for (var a = 1; a <= density; a++) {
          final p = _toward(vl, _bottomPoint, tt[a]);
          for (var b = 1; b <= density; b++) {
            final q = _toward(vr, _bottomPoint, tt[b]);
            final n = infiniteLineIntersection((p, vr), (q, vl));
            if (n != null) out.add(n);
          }
        }
      }
    } else {
      final left = cornerX;
      for (var i = 0; i <= density; i++) {
        for (var k = 0; k <= density; k++) {
          out.add(Vec2(left + width * i / density, _rowY(k)));
        }
      }
      for (var j = 1; j <= density; j++) {
        for (final p in [Vec2(left, top), Vec2(left + width, top), Vec2(left + width, bottom), Vec2(left, bottom)]) {
          out.add(_toward(vl, p, tt[j]));
        }
      }
    }
    return out;
  }

  /// Posição de cada alça.
  Map<PerspectiveHandle, Vec2> handles() => {
        PerspectiveHandle.horizon: Vec2(cornerX, horizonY),
        PerspectiveHandle.vpLeft: vl,
        if (isTwoPoint) PerspectiveHandle.vpRight: vr,
        PerspectiveHandle.top: Vec2(cornerX, top),
        PerspectiveHandle.bottom: isTwoPoint ? Vec2(cornerX, bottom) : Vec2(cornerX + width, bottom),
      };

  /// A grade com a alça [h] movida para [to].
  PerspectiveGrid moveHandle(PerspectiveHandle h, Vec2 to) {
    switch (h) {
      case PerspectiveHandle.horizon:
        return copyWith(horizonY: to.y);
      case PerspectiveHandle.vpLeft:
        return copyWith(vpLeft: to.x);
      case PerspectiveHandle.vpRight:
        return copyWith(vpRight: to.x);
      case PerspectiveHandle.top:
        return copyWith(cornerX: to.x, top: math.min(to.y, bottom - 1));
      case PerspectiveHandle.bottom:
        return isTwoPoint
            ? copyWith(bottom: math.max(to.y, top + 1))
            : copyWith(width: math.max(to.x - cornerX, 1), bottom: math.max(to.y, top + 1));
    }
  }

  /// Direções de fuga a partir de [from]: para os pontos de fuga, vertical e
  /// horizontal.
  List<Vec2> directionsFrom(Vec2 from) {
    final out = <Vec2>[const Vec2(0, 1), const Vec2(1, 0)];
    for (final vp in [vl, if (isTwoPoint) vr]) {
      final d = vp - from;
      if (d.length > 1e-9) out.add(d.unit);
    }
    return out;
  }

  /// Projeta [p] na direção de fuga mais próxima a partir de [from]; se
  /// nenhuma estiver a menos de [maxDegrees], devolve [p] sem mudar.
  Vec2 lockTo(Vec2 from, Vec2 p, {double maxDegrees = 15}) {
    final v = p - from;
    final len = v.length;
    if (len < 1e-9) return p;
    Vec2? best;
    var bestAngle = maxDegrees * math.pi / 180;
    for (final d in directionsFrom(from)) {
      // Cada direção vale nos dois sentidos.
      final cos = (v.dot(d) / len).clamp(-1.0, 1.0).toDouble();
      final angle = math.acos(cos.abs());
      if (angle < bestAngle) {
        bestAngle = angle;
        best = d;
      }
    }
    if (best == null) return p;
    final along = v.dot(best);
    return Vec2(from.x + best.x * along, from.y + best.y * along);
  }

  Map<String, dynamic> toJson() => {
        'mode': mode.name,
        'hy': horizonY,
        'vl': vpLeft,
        'vr': vpRight,
        'cx': cornerX,
        'top': top,
        'bot': bottom,
        'w': width,
        'n': density,
        if (!showLeft) 'sl': false,
        if (!showRight) 'sr': false,
        if (!showFloor) 'sf': false,
        if (!showHorizon) 'sh': false,
        if (!visible) 'vis': false,
        if (lockDirections) 'lock': true,
      };

  factory PerspectiveGrid.fromJson(Map<String, dynamic> json) {
    double d(String k, double fallback) => (json[k] as num?)?.toDouble() ?? fallback;
    return PerspectiveGrid(
      mode: PerspectiveMode.fromName(json['mode'] as String?),
      horizonY: d('hy', 0),
      vpLeft: d('vl', -1000),
      vpRight: d('vr', 1000),
      cornerX: d('cx', 0),
      top: d('top', -500),
      bottom: d('bot', 500),
      width: d('w', 0),
      density: ((json['n'] as num?)?.toInt() ?? 8).clamp(minDensity, maxDensity).toInt(),
      showLeft: json['sl'] as bool? ?? true,
      showRight: json['sr'] as bool? ?? true,
      showFloor: json['sf'] as bool? ?? true,
      showHorizon: json['sh'] as bool? ?? true,
      visible: json['vis'] as bool? ?? true,
      lockDirections: json['lock'] as bool? ?? false,
    );
  }
}
