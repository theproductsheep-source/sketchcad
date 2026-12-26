import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/document.dart';
import '../core/geometry.dart';
import '../core/theme.dart';
import 'shape_painting.dart';

/// Miniatura de um desenho numa moldura.
class DrawingThumbnail extends StatelessWidget {
  const DrawingThumbnail({
    super.key,
    required this.document,
    required this.width,
    required this.height,
  });

  final SketchDocument? document;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    final doc = document;
    return Container(
      width: width,
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.canvas,
        borderRadius: BorderRadius.circular(controlRadius),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(controlRadius),
        border: Border.all(color: c.line),
      ),
      child: doc == null
          ? null
          : CustomPaint(painter: ThumbnailPainter(doc, c, padding: width > 100 ? 14 : 5)),
    );
  }
}

/// Desenha o conteúdo de um desenho encaixado na área disponível.
class ThumbnailPainter extends CustomPainter {
  ThumbnailPainter(this.document, this.colors, {this.padding = 14});

  final SketchDocument document;
  final CadColors colors;
  final double padding;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = colors.canvas);

    final box = document.contentBounds;
    if (box == null) return;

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
      // Setas e textos das cotas viram borrões nas miniaturas pequenas.
      if (size.width < 100 && shape is DimensionShape) continue;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..strokeCap = StrokeCap.round
        ..color = shapeColor(colors, document, shape);
      drawShape(canvas, shape, toScreen, scale, paint, shape.style.dash);
    }
  }

  @override
  bool shouldRepaint(ThumbnailPainter oldDelegate) => true;
}
