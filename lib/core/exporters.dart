import 'dart:math' as math;

import 'document.dart';
import 'geometry.dart';
import 'text.dart';
import 'units.dart';

/// 1 pixel de tela (96 dpi) em milímetros. As espessuras e os textos do
/// desenho são guardados em pixels; a exportação os converte com este fator.
const pxToMm = 25.4 / 96;

/// Formatos de exportação.
enum ExportFormat {
  dxf,
  svg,
  png;

  String get extension => name;

  static ExportFormat fromName(String? name) =>
      ExportFormat.values.firstWhere((f) => f.name == name, orElse: () => ExportFormat.dxf);
}

/// Escolhas do diálogo Exportar.
class ExportOptions {
  const ExportOptions({
    this.format = ExportFormat.dxf,
    this.includeDimensions = true,
    this.keepLayers = true,
    this.onlySelection = false,
    this.unit = LengthUnit.mm,
    this.pngScale = 2,
    this.transparent = false,
    this.includePerspective = false,
  });

  final ExportFormat format;
  final bool includeDimensions;

  /// Mantém camadas e cores; desligado, tudo sai preto numa camada só.
  final bool keepLayers;
  final bool onlySelection;

  /// Unidade dos valores no DXF.
  final LengthUnit unit;

  /// Multiplicador de resolução do PNG (1, 2 ou 4).
  final int pngScale;
  final bool transparent;

  /// Inclui a grade de perspectiva (guia) no arquivo.
  final bool includePerspective;

  ExportOptions copyWith({
    ExportFormat? format,
    bool? includeDimensions,
    bool? keepLayers,
    bool? onlySelection,
    LengthUnit? unit,
    int? pngScale,
    bool? transparent,
    bool? includePerspective,
  }) =>
      ExportOptions(
        format: format ?? this.format,
        includeDimensions: includeDimensions ?? this.includeDimensions,
        keepLayers: keepLayers ?? this.keepLayers,
        onlySelection: onlySelection ?? this.onlySelection,
        unit: unit ?? this.unit,
        pngScale: pngScale ?? this.pngScale,
        transparent: transparent ?? this.transparent,
        includePerspective: includePerspective ?? this.includePerspective,
      );
}

/// Tudo o que um exportador precisa saber, sem depender da tela.
class ExportContext {
  const ExportContext({
    required this.doc,
    required this.options,
    required this.layerName,
    required this.dimText,
    this.selection = const {},
  });

  final SketchDocument doc;
  final ExportOptions options;

  /// Nome (já traduzido) da camada [index].
  final String Function(int index) layerName;

  /// Texto de uma cota na unidade do desenho.
  final String Function(DimensionShape dim) dimText;

  /// Objetos selecionados, usados com [ExportOptions.onlySelection].
  final Set<String> selection;

  /// Objetos que entram no arquivo, na ordem de criação.
  List<Shape> get shapes => [
        for (final s in doc.visibleShapes)
          if ((!options.onlySelection || selection.contains(s.id)) &&
              (options.includeDimensions || s is! DimensionShape))
            s,
      ];

  /// Caixa envolvente dos objetos exportados, ou nula se não houver nenhum.
  BBox? get bounds {
    BBox? box;
    for (final s in shapes) {
      box = box == null ? s.bounds : box.union(s.bounds);
    }
    return box;
  }
}

// ----------------------------------------------------------- cores e traços

const _inkColor = 0xFF1B1F2A;
const _furnitureColor = 0xFF30A46C;
const _dimensionColor = 0xFFF76B15;

/// Cor ARGB de um objeto na exportação: a própria, a da camada ou a padrão
/// de impressão (independente do tema claro ou escuro da tela).
int exportColor(SketchDocument doc, Shape shape) {
  final custom = shape.style.color;
  if (custom != null) return custom;
  if (shape is DimensionShape) return _dimensionColor;
  final layer = doc.layers[shape.layer];
  final layerColor = layer.color;
  if (layerColor != null) return layerColor;
  return switch (layer.builtin) {
    1 => _furnitureColor,
    2 => _dimensionColor,
    _ => _inkColor,
  };
}

/// Espessura do traço em pixels de tela.
double exportWidthPx(SketchDocument doc, Shape shape) {
  final custom = shape.style.width;
  if (custom != null) return custom;
  if (shape is DimensionShape) return 1.2;
  return switch (doc.layers[shape.layer].builtin) {
    0 => 1.6,
    1 => 1.4,
    2 => 1.0,
    _ => 1.4,
  };
}

/// Cor ARGB como "#rrggbb".
String hexColor(int argb) => '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

/// Número com até [decimals] casas, sem zeros à direita.
String fmtNum(double v, [int decimals = 3]) {
  if (v.abs() < 0.5 * math.pow(10, -decimals)) return '0';
  var s = v.toStringAsFixed(decimals);
  if (s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }
  return s;
}

String xmlEscape(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// Pontos da cota que formam a seta: ponta, e os dois cantos da base.
List<Vec2> arrowHead(DimArrow arrow) {
  final length = 9 * pxToMm;
  final half = 3 * pxToMm;
  final back = arrow.tip - arrow.dir * length;
  final normal = Vec2(-arrow.dir.y, arrow.dir.x);
  return [arrow.tip, back + normal * half, back - normal * half];
}

/// Onde o texto da cota fica (centro), em mm.
Vec2 dimensionTextCenter(DimensionShape dim) {
  final g = dim.geometry;
  return g.textAt + g.textShift * ((dim.textSize * 0.65 + 3) * pxToMm);
}

// ------------------------------------------------------------------- SVG

/// Gera um arquivo SVG (unidades em milímetros, camadas como grupos).
String buildSvg(ExportContext ctx, {List<Segment> extraGuides = const []}) {
  final shapes = ctx.shapes;
  final box = ctx.bounds ?? const BBox(0, 0, 100, 100);
  final margin = math.max(5.0, math.max(box.width, box.height) * 0.03);
  final x0 = box.x - margin;
  final y0 = box.y - margin;
  final w = box.width + 2 * margin;
  final h = box.height + 2 * margin;

  final out = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
    ..writeln('<svg xmlns="http://www.w3.org/2000/svg" '
        'viewBox="${fmtNum(x0)} ${fmtNum(y0)} ${fmtNum(w)} ${fmtNum(h)}" '
        'width="${fmtNum(w)}mm" height="${fmtNum(h)}mm">')
    ..writeln('<title>${xmlEscape(ctx.doc.name)}</title>');

  if (ctx.options.keepLayers) {
    for (var i = 0; i < ctx.doc.layerCount; i++) {
      final group = shapes.where((s) => s.layer == i).toList();
      if (group.isEmpty) continue;
      out.writeln('<g id="${xmlEscape(ctx.layerName(i))}" fill="none" '
          'stroke-linecap="round" stroke-linejoin="round">');
      for (final s in group) {
        out.writeln(_svgShape(ctx, s));
      }
      out.writeln('</g>');
    }
  } else {
    out.writeln('<g fill="none" stroke-linecap="round" stroke-linejoin="round">');
    for (final s in shapes) {
      out.writeln(_svgShape(ctx, s));
    }
    out.writeln('</g>');
  }

  if (extraGuides.isNotEmpty) {
    out.writeln('<g id="perspectiva" fill="none" stroke="#378ADD" stroke-width="0.15" opacity="0.7">');
    for (final seg in extraGuides) {
      out.writeln('<line x1="${fmtNum(seg.$1.x)}" y1="${fmtNum(seg.$1.y)}" '
          'x2="${fmtNum(seg.$2.x)}" y2="${fmtNum(seg.$2.y)}"/>');
    }
    out.writeln('</g>');
  }
  out.writeln('</svg>');
  return out.toString();
}

String _svgStroke(ExportContext ctx, Shape s) {
  final color = ctx.options.keepLayers ? exportColor(ctx.doc, s) : _inkColor;
  final width = exportWidthPx(ctx.doc, s) * pxToMm;
  final dash = switch (s.style.dash) {
    LineDash.solid => '',
    LineDash.dashed => ' stroke-dasharray="${fmtNum(9 * pxToMm)} ${fmtNum(5 * pxToMm)}"',
    LineDash.dotted =>
      ' stroke-dasharray="0.01 ${fmtNum(math.max(width * 2, 4 * pxToMm))}"',
  };
  return 'stroke="${hexColor(color)}" stroke-width="${fmtNum(width)}"$dash';
}

String _svgShape(ExportContext ctx, Shape s) {
  final stroke = _svgStroke(ctx, s);
  switch (s) {
    case LineShape line:
      return '<line x1="${fmtNum(line.a.x)}" y1="${fmtNum(line.a.y)}" '
          'x2="${fmtNum(line.b.x)}" y2="${fmtNum(line.b.y)}" $stroke/>';
    case RectShape rect:
      if (rect.isRotated) {
        final pts = [for (final p in rect.corners) '${fmtNum(p.x)},${fmtNum(p.y)}'].join(' ');
        return '<polygon points="$pts" $stroke/>';
      }
      return '<rect x="${fmtNum(rect.origin.x)}" y="${fmtNum(rect.origin.y)}" '
          'width="${fmtNum(rect.width)}" height="${fmtNum(rect.height)}" $stroke/>';
    case CircleShape circle:
      return '<circle cx="${fmtNum(circle.center.x)}" cy="${fmtNum(circle.center.y)}" '
          'r="${fmtNum(circle.radius)}" $stroke/>';
    case ArcShape arc:
      final a = pointOnCircle(arc.center, arc.radius, arc.start);
      final b = pointOnCircle(arc.center, arc.radius, arc.end);
      // Um comando A que volta ao ponto de partida não desenha nada.
      if (fmtNum(a.x) == fmtNum(b.x) && fmtNum(a.y) == fmtNum(b.y) && arc.sweep > math.pi) {
        return '<circle cx="${fmtNum(arc.center.x)}" cy="${fmtNum(arc.center.y)}" '
            'r="${fmtNum(arc.radius)}" $stroke/>';
      }
      final large = arc.sweep > math.pi ? 1 : 0;
      // Nossos ângulos crescem no sentido anti-horário da tela (sweep-flag 0).
      return '<path d="M${fmtNum(a.x)} ${fmtNum(a.y)} A${fmtNum(arc.radius)} ${fmtNum(arc.radius)} '
          '0 $large 0 ${fmtNum(b.x)} ${fmtNum(b.y)}" $stroke/>';
    case PolylineShape poly:
      final pts = poly.points.map((p) => '${fmtNum(p.x)},${fmtNum(p.y)}').join(' ');
      return poly.closed
          ? '<polygon points="$pts" $stroke/>'
          : '<polyline points="$pts" $stroke/>';
    case FreehandShape free:
      final pts = free.points;
      if (pts.length == 1) {
        final width = exportWidthPx(ctx.doc, s) * pxToMm;
        final c = hexColor(ctx.options.keepLayers ? exportColor(ctx.doc, s) : _inkColor);
        return '<circle cx="${fmtNum(pts.first.x)}" cy="${fmtNum(pts.first.y)}" '
            'r="${fmtNum(width / 2)}" fill="$c" stroke="none"/>';
      }
      if (free.pressures == null || s.style.dash != LineDash.solid) {
        final list = pts.map((p) => '${fmtNum(p.x)},${fmtNum(p.y)}').join(' ');
        return '<polyline points="$list" $stroke/>';
      }
      final base = exportWidthPx(ctx.doc, s) * pxToMm;
      final color = hexColor(ctx.options.keepLayers ? exportColor(ctx.doc, s) : _inkColor);
      final b = StringBuffer('<g stroke="$color">');
      for (var i = 0; i + 1 < pts.length; i++) {
        final w = base * (free.factorAt(i) + free.factorAt(i + 1)) / 2;
        b.write('<line x1="${fmtNum(pts[i].x)}" y1="${fmtNum(pts[i].y)}" '
            'x2="${fmtNum(pts[i + 1].x)}" y2="${fmtNum(pts[i + 1].y)}" '
            'stroke-width="${fmtNum(w)}"/>');
      }
      b.write('</g>');
      return b.toString();
    case DimensionShape dim:
      final color = hexColor(ctx.options.keepLayers ? exportColor(ctx.doc, dim) : _inkColor);
      final g = dim.geometry;
      final b = StringBuffer('<g $stroke>');
      for (final seg in g.lines) {
        b.write('<line x1="${fmtNum(seg.$1.x)}" y1="${fmtNum(seg.$1.y)}" '
            'x2="${fmtNum(seg.$2.x)}" y2="${fmtNum(seg.$2.y)}"/>');
      }
      for (final arrow in g.arrows) {
        final pts = arrowHead(arrow).map((p) => '${fmtNum(p.x)},${fmtNum(p.y)}').join(' ');
        b.write('<polygon points="$pts" fill="$color" stroke="none"/>');
      }
      final c = dimensionTextCenter(dim);
      final deg = g.textAngle * 180 / math.pi;
      b.write('<text x="${fmtNum(c.x)}" y="${fmtNum(c.y)}" text-anchor="middle" '
          'dominant-baseline="central" font-family="sans-serif" '
          'font-size="${fmtNum(dim.textSize * pxToMm)}" fill="$color" stroke="none" '
          'transform="rotate(${fmtNum(deg)} ${fmtNum(c.x)} ${fmtNum(c.y)})">'
          '${xmlEscape(ctx.dimText(dim))}</text>');
      b.write('</g>');
      return b.toString();
  }
}

// ------------------------------------------------------------------- DXF

/// Cores básicas do AutoCAD (índice, r, g, b) usadas para aproximar a cor.
const _aci = <(int, int, int, int)>[
  (1, 255, 0, 0),
  (2, 255, 255, 0),
  (3, 0, 255, 0),
  (4, 0, 255, 255),
  (5, 0, 0, 255),
  (6, 255, 0, 255),
  (7, 0, 0, 0),
  (8, 128, 128, 128),
  (9, 192, 192, 192),
  (30, 255, 127, 0),
];

/// Índice de cor do AutoCAD mais próximo de [argb].
int nearestAci(int argb) {
  if (argb == _furnitureColor) return 3; // o mais próximo seria um cinza
  final r = (argb >> 16) & 0xFF, g = (argb >> 8) & 0xFF, b = argb & 0xFF;
  var best = 7;
  var bestDist = 1 << 30;
  for (final c in _aci) {
    final d = (c.$2 - r) * (c.$2 - r) + (c.$3 - g) * (c.$3 - g) + (c.$4 - b) * (c.$4 - b);
    if (d < bestDist) {
      bestDist = d;
      best = c.$1;
    }
  }
  return best;
}

String _asciiName(String name, int fallback) {
  final sb = StringBuffer();
  for (final r in stripAccents(name).runes) {
    final ch = String.fromCharCode(r);
    if (RegExp(r'[A-Za-z0-9_\-]').hasMatch(ch)) {
      sb.write(ch);
    } else {
      sb.write('_');
    }
  }
  final s = sb.toString();
  return s.replaceAll('_', '').isEmpty ? 'Camada$fallback' : s;
}

/// Gera um DXF no formato R12 (AC1009), aceito por praticamente todo CAD.
/// O eixo Y é invertido (a tela cresce para baixo; o DXF, para cima).
String buildDxf(ExportContext ctx, {List<Segment> extraGuides = const []}) {
  final unit = ctx.options.unit;
  double v(double mm) => unit.fromMm(mm);
  // Em metros, 3 casas arredondariam tudo para o milímetro.
  String n6(double value) => fmtNum(value, 6);
  String x(double mm) => n6(v(mm));
  String y(double mm) => n6(v(-mm));

  // Nomes de camada: ASCII e sem repetição. Para o CAD, "Parede" e "PAREDE"
  // são a mesma camada.
  const guideLayer = 'PERSPECTIVA';
  final names = <String>[];
  final used = {if (extraGuides.isNotEmpty) guideLayer};
  for (var i = 0; i < ctx.doc.layerCount; i++) {
    var n = _asciiName(ctx.layerName(i), i + 1);
    while (!used.add(n.toUpperCase())) {
      n = '$n${i + 1}';
    }
    names.add(n);
  }
  final keep = ctx.options.keepLayers;

  final out = StringBuffer();
  void g(int code, Object value) => out.write('${code.toString().padLeft(3)}\n$value\n');

  // O R12 não tem onde guardar a unidade; o comentário faz o SketchCAD abrir
  // o próprio arquivo no tamanho certo.
  g(999, '$dxfUnitComment${unit.name}');
  g(0, 'SECTION');
  g(2, 'HEADER');
  g(9, r'$ACADVER');
  g(1, 'AC1009');
  g(0, 'ENDSEC');

  g(0, 'SECTION');
  g(2, 'TABLES');
  g(0, 'TABLE');
  g(2, 'LTYPE');
  g(70, 1);
  g(0, 'LTYPE');
  g(2, 'CONTINUOUS');
  g(70, 0);
  g(3, 'Solid line');
  g(72, 65);
  g(73, 0);
  g(40, '0.0');
  g(0, 'ENDTAB');

  final layerNames = keep ? [...names, if (extraGuides.isNotEmpty) guideLayer] : ['0'];
  g(0, 'TABLE');
  g(2, 'LAYER');
  g(70, layerNames.length);
  for (final n in layerNames) {
    g(0, 'LAYER');
    g(2, n);
    g(70, 0);
    g(62, n == guideLayer ? 5 : 7);
    g(6, 'CONTINUOUS');
  }
  g(0, 'ENDTAB');

  g(0, 'TABLE');
  g(2, 'STYLE');
  g(70, 1);
  g(0, 'STYLE');
  g(2, 'STANDARD');
  g(70, 0);
  g(40, '0.0');
  g(41, '1.0');
  g(50, '0.0');
  g(71, 0);
  g(42, '0.2');
  g(3, 'txt');
  g(4, '');
  g(0, 'ENDTAB');
  g(0, 'ENDSEC');

  g(0, 'SECTION');
  g(2, 'ENTITIES');

  void header(String type, Shape s) {
    g(0, type);
    g(8, keep ? names[s.layer] : '0');
    g(62, keep ? nearestAci(exportColor(ctx.doc, s)) : 7);
  }

  void line(Shape s, Vec2 a, Vec2 b) {
    header('LINE', s);
    g(10, x(a.x));
    g(20, y(a.y));
    g(30, '0.0');
    g(11, x(b.x));
    g(21, y(b.y));
    g(31, '0.0');
  }

  void polyline(Shape s, List<Vec2> pts, bool closed) {
    header('POLYLINE', s);
    g(66, 1);
    g(70, closed ? 1 : 0);
    for (final p in pts) {
      g(0, 'VERTEX');
      g(8, keep ? names[s.layer] : '0');
      g(10, x(p.x));
      g(20, y(p.y));
      g(30, '0.0');
    }
    g(0, 'SEQEND');
    g(8, keep ? names[s.layer] : '0');
  }

  for (final s in ctx.shapes) {
    switch (s) {
      case LineShape l:
        line(l, l.a, l.b);
      case RectShape r:
        polyline(r, r.corners, true);
      case CircleShape c:
        header('CIRCLE', c);
        g(10, x(c.center.x));
        g(20, y(c.center.y));
        g(30, '0.0');
        g(40, n6(v(c.radius)));
      case ArcShape a:
        header('ARC', a);
        g(10, x(a.center.x));
        g(20, y(a.center.y));
        g(30, '0.0');
        g(40, n6(v(a.radius)));
        // Com o Y invertido os ângulos anti-horários continuam os mesmos.
        g(50, n6(normalizeAngle(a.start) * 180 / math.pi));
        g(51, n6(normalizeAngle(a.end) * 180 / math.pi));
      case PolylineShape p:
        polyline(p, p.points, p.closed);
      case FreehandShape f:
        if (f.points.length >= 2) polyline(f, f.points, false);
      case DimensionShape d:
        final geo = d.geometry;
        for (final seg in geo.lines) {
          line(d, seg.$1, seg.$2);
        }
        for (final arrow in geo.arrows) {
          final head = arrowHead(arrow);
          line(d, head[0], head[1]);
          line(d, head[0], head[2]);
        }
        final c = dimensionTextCenter(d);
        header('TEXT', d);
        g(10, x(c.x));
        g(20, y(c.y));
        g(30, '0.0');
        g(40, n6(v(d.textSize * pxToMm)));
        g(1, _dxfText(ctx.dimText(d)));
        g(50, n6(-geo.textAngle * 180 / math.pi));
        g(72, 1);
        g(11, x(c.x));
        g(21, y(c.y));
        g(31, '0.0');
        g(73, 2);
    }
  }

  for (final seg in extraGuides) {
    g(0, 'LINE');
    g(8, keep ? guideLayer : '0');
    g(62, 5);
    g(10, x(seg.$1.x));
    g(20, y(seg.$1.y));
    g(30, '0.0');
    g(11, x(seg.$2.x));
    g(21, y(seg.$2.y));
    g(31, '0.0');
  }

  g(0, 'ENDSEC');
  g(0, 'EOF');
  return out.toString();
}

/// Começo do comentário que guarda a unidade do DXF.
const dxfUnitComment = 'SketchCAD units=';

/// Texto do DXF R12: só ASCII. Os símbolos de grau, diâmetro e mais ou menos
/// têm códigos próprios, os acentos saem e o resto vira "?".
String _dxfText(String s) {
  final sb = StringBuffer();
  for (final r in stripAccents(s).runes) {
    sb.write(switch (r) {
      0xB0 => '%%d',
      0xD8 || 0x2300 => '%%c',
      0xB1 => '%%p',
      >= 32 && < 128 => String.fromCharCode(r),
      _ => '?',
    });
  }
  return sb.toString();
}
