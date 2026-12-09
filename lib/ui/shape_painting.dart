import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/geometry.dart';
import '../core/theme.dart';

/// Converte um ponto do desenho (mm) para a posição na tela (px).
typedef ToScreen = Offset Function(Vec2 p);

/// Cor do traço de cada camada.
Color layerColor(CadColors colors, int layer) => switch (layer) {
      0 => colors.stroke,
      1 => colors.strokeMuted,
      _ => colors.accent,
    };

double layerStrokeWidth(int layer) => switch (layer) {
      0 => 1.6,
      1 => 1.4,
      _ => 1.0,
    };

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
