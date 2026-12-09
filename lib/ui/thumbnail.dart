import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/document.dart';
import '../core/geometry.dart';
import '../core/theme.dart';
import 'shape_painting.dart';

/// Miniatura de um desenho, usada nos recentes da tela inicial.
class ThumbnailPainter extends CustomPainter {
  ThumbnailPainter(this.document, this.colors);

  final SketchDocument document;
  final CadColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = colors.canvas);

    final gridPaint = Paint()
      ..color = colors.grid
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 10) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (var y = 0.0; y < size.height; y += 10) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final box = document.contentBounds;
    if (box == null) return;

    const padding = 14.0;
    final availW = math.max(size.width - padding * 2, 1.0);
    final availH = math.max(size.height - padding * 2, 1.0);
    final scale = math.min(
      availW / math.max(box.width, 1e-3),
      availH / math.max(box.height, 1e-3),
    );
    final center = box.center;
    final origin = Offset(size.width / 2 - center.x * scale, size.height / 2 - center.y * scale);
    Offset toScreen(Vec2 p) => Offset(origin.dx + p.x * scale, origin.dy + p.y * scale);

    for (final shape in document.visibleShapes) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.min(shapeWidth(document, shape), 2.4)
        ..strokeCap = StrokeCap.round
        ..color = shapeColor(colors, document, shape);
      drawShape(canvas, shape, toScreen, scale, paint, shape.style.dash);
    }
  }

  @override
  bool shouldRepaint(ThumbnailPainter oldDelegate) => true;
}
