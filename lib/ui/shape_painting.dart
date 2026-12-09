import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/document.dart';
import '../core/geometry.dart';
import '../core/theme.dart';

/// Converte um ponto do desenho (mm) para a posição na tela (px).
typedef ToScreen = Offset Function(Vec2 p);

/// Cor padrão de uma camada: a escolhida pelo usuário ou a do tema.
Color layerBaseColor(CadColors colors, Layer layer) {
  final custom = layer.color;
  if (custom != null) return Color(custom);
  return switch (layer.builtin) {
    0 => colors.stroke,
    1 => colors.strokeMuted,
    2 => colors.accent,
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
  return layerBaseColor(colors, doc.layers[shape.layer]);
}

/// Espessura final (px) de um objeto: a própria ou a da camada.
double shapeWidth(SketchDocument doc, Shape shape) =>
    shape.style.width ?? layerDefaultWidth(doc.layers[shape.layer]);

/// Desenha o objeto com o traço (contínuo, tracejado ou pontilhado) pedido.
void drawShape(
  Canvas canvas,
  Shape shape,
  ToScreen toScreen,
  double scale,
  Paint paint,
  LineDash dash,
) {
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

void paintShape(Canvas canvas, Shape shape, ToScreen toScreen, double scale, Paint paint) {
  switch (shape) {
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
  }
  return path;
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
