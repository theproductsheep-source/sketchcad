import 'dart:math' as math;
import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../core/document.dart';
import '../core/geometry.dart';
import '../core/theme.dart';
import '../core/units.dart';

/// Converte um ponto do desenho (mm) para a posição na tela (px).
typedef ToScreen = Offset Function(Vec2 p);

/// Texto mostrado numa cota.
typedef DimLabeler = String Function(DimensionShape dim);

/// Formata as cotas na unidade do desenho, com o separador decimal do idioma.
DimLabeler dimLabeler(LengthUnit unit, String locale) {
  String fmt(double value, int decimals) {
    final format = NumberFormat.decimalPatternDigits(locale: locale, decimalDigits: decimals);
    format.turnOffGrouping();
    final v = value.abs() < 0.5 / math.pow(10, decimals) ? 0.0 : value;
    return format.format(v);
  }

  return (dim) => dim.label(fmt, unit.fromMm);
}

/// Cores das camadas Mobiliário e Cotas enquanto o usuário não escolhe outra.
const furnitureColor = Color(0xFF30A46C);
const dimensionColor = Color(0xFFF76B15);

/// Cor padrão de uma camada: a escolhida pelo usuário ou a do tema.
Color layerBaseColor(CadColors colors, Layer layer) {
  final custom = layer.color;
  if (custom != null) return Color(custom);
  return switch (layer.builtin) {
    0 => colors.stroke,
    1 => furnitureColor,
    2 => dimensionColor,
    _ => colors.stroke,
  };
}

/// Espessura padrão (px) dos objetos de uma camada.
double layerDefaultWidth(Layer layer) => switch (layer.builtin) {
      0 => 1.6,
      1 => 1.4,
      2 => 1.0,
      _ => 1.4,
    };

/// Cor final de um objeto: a própria ou a da camada.
Color shapeColor(CadColors colors, SketchDocument doc, Shape shape) {
  final custom = shape.style.color;
  if (custom != null) return Color(custom);
  if (shape is DimensionShape) return dimensionColor;
  return layerBaseColor(colors, doc.layers[shape.layer]);
}

/// Espessura final (px) de um objeto: a própria ou a da camada.
double shapeWidth(SketchDocument doc, Shape shape) =>
    shape.style.width ??
    (shape is DimensionShape ? 1.2 : layerDefaultWidth(doc.layers[shape.layer]));

/// Desenha o objeto com o traço (contínuo, tracejado ou pontilhado) pedido.
void drawShape(
  Canvas canvas,
  Shape shape,
  ToScreen toScreen,
  double scale,
  Paint paint,
  LineDash dash, {
  DimLabeler? labeler,
}) {
  if (shape is DimensionShape) {
    paintShape(canvas, shape, toScreen, scale, paint, labeler: labeler);
    return;
  }
  switch (dash) {
    case LineDash.solid:
      paintShape(canvas, shape, toScreen, scale, paint);
    case LineDash.dashed:
      paintDashed(canvas, shapePath(shape, toScreen, scale), paint, dash: 9, gap: 5);
    case LineDash.dotted:
      paintDashed(canvas, shapePath(shape, toScreen, scale), paint,
          dash: 0.1, gap: math.max(paint.strokeWidth * 2, 4));
  }
}

/// Traço à mão livre: pontas arredondadas e, com pressão, espessura variável.
void paintFreehand(Canvas canvas, FreehandShape free, ToScreen toScreen, Paint paint) {
  final p = Paint()
    ..color = paint.color
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true
    ..maskFilter = paint.maskFilter
    ..strokeWidth = paint.strokeWidth;
  final pts = [for (final v in free.points) toScreen(v)];
  if (pts.length == 1) {
    canvas.drawPoints(PointMode.points, pts, p);
    return;
  }
  if (free.pressures == null) {
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      path.lineTo(pts[i].dx, pts[i].dy);
    }
    canvas.drawPath(path, p);
    return;
  }
  for (var i = 0; i + 1 < pts.length; i++) {
    p.strokeWidth = paint.strokeWidth * (free.factorAt(i) + free.factorAt(i + 1)) / 2;
    canvas.drawLine(pts[i], pts[i + 1], p);
  }
}

void paintShape(
  Canvas canvas,
  Shape shape,
  ToScreen toScreen,
  double scale,
  Paint paint, {
  DimLabeler? labeler,
}) {
  switch (shape) {
    case ArcShape arc:
      canvas.drawPath(shapePath(arc, toScreen, scale), paint);
    case PolylineShape poly:
      canvas.drawPath(shapePath(poly, toScreen, scale), paint);
    case FreehandShape free:
      paintFreehand(canvas, free, toScreen, paint);
    case DimensionShape dim:
      paintDimension(canvas, dim, toScreen, paint, labeler);
    case LineShape line:
      canvas.drawLine(toScreen(line.a), toScreen(line.b), paint);
    case RectShape rect:
      final o = toScreen(rect.origin);
      canvas.drawRect(Rect.fromLTWH(o.dx, o.dy, rect.width * scale, rect.height * scale), paint);
    case CircleShape circle:
      canvas.drawCircle(toScreen(circle.center), circle.radius * scale, paint);
  }
}

Path shapePath(Shape shape, ToScreen toScreen, double scale) {
  final path = Path();
  switch (shape) {
    case LineShape line:
      final a = toScreen(line.a);
      final b = toScreen(line.b);
      path
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy);
    case RectShape rect:
      final o = toScreen(rect.origin);
      path.addRect(Rect.fromLTWH(o.dx, o.dy, rect.width * scale, rect.height * scale));
    case CircleShape circle:
      path.addOval(Rect.fromCircle(center: toScreen(circle.center), radius: circle.radius * scale));
    case ArcShape arc:
      // O Flutter mede ângulos no sentido horário; os nossos são anti-horários.
      path.addArc(
        Rect.fromCircle(center: toScreen(arc.center), radius: arc.radius * scale),
        -(arc.start + arc.sweep),
        arc.sweep,
      );
    case PolylineShape poly:
      final pts = [for (final p in poly.points) toScreen(p)];
      path.moveTo(pts.first.dx, pts.first.dy);
      for (var i = 1; i < pts.length; i++) {
        path.lineTo(pts[i].dx, pts[i].dy);
      }
      if (poly.closed) path.close();
    case FreehandShape free:
      final pts = [for (final p in free.points) toScreen(p)];
      path.moveTo(pts.first.dx, pts.first.dy);
      if (pts.length == 1) path.lineTo(pts.first.dx + 0.01, pts.first.dy);
      for (var i = 1; i < pts.length; i++) {
        path.lineTo(pts[i].dx, pts[i].dy);
      }
    case DimensionShape dim:
      for (final seg in dim.geometry.lines) {
        final a = toScreen(seg.$1);
        final b = toScreen(seg.$2);
        path
          ..moveTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy);
      }
  }
  return path;
}

/// Desenha a cota: linhas, setas e o texto (se houver [labeler]).
void paintDimension(
  Canvas canvas,
  DimensionShape dim,
  ToScreen toScreen,
  Paint paint,
  DimLabeler? labeler,
) {
  final g = dim.geometry;
  for (final seg in g.lines) {
    canvas.drawLine(toScreen(seg.$1), toScreen(seg.$2), paint);
  }
  final fill = Paint()
    ..style = PaintingStyle.fill
    ..color = paint.color;
  const arrowLength = 9.0;
  const arrowHalf = 3.0;
  for (final arrow in g.arrows) {
    final tip = toScreen(arrow.tip);
    final dir = Offset(arrow.dir.x, arrow.dir.y);
    final back = tip - dir * arrowLength;
    final normal = Offset(-dir.dy, dir.dx);
    canvas.drawPath(
      Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(back.dx + normal.dx * arrowHalf, back.dy + normal.dy * arrowHalf)
        ..lineTo(back.dx - normal.dx * arrowHalf, back.dy - normal.dy * arrowHalf)
        ..close(),
      fill,
    );
  }
  if (labeler == null) return;
  final painter = TextPainter(
    text: TextSpan(
      text: labeler(dim),
      style: TextStyle(
        fontFamily: uiFont,
        color: paint.color,
        fontSize: dim.textSize,
        height: 1.1,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final shift = Offset(g.textShift.x, g.textShift.y) * (dim.textSize * 0.65 + 3);
  final center = toScreen(g.textAt) + shift;
  canvas
    ..save()
    ..translate(center.dx, center.dy)
    ..rotate(g.textAngle);
  painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
  canvas.restore();
}

/// Desenha [path] tracejado.
void paintDashed(Canvas canvas, Path path, Paint paint, {double dash = 6, double gap = 4}) {
  for (final metric in path.computeMetrics()) {
    var distance = 0.0;
    while (distance < metric.length) {
      final end = math.min(distance + dash, metric.length);
      canvas.drawPath(metric.extractPath(distance, end), paint);
      distance += dash + gap;
    }
  }
}
