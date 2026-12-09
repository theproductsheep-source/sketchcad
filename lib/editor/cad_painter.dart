import 'package:flutter/material.dart';

import '../core/geometry.dart';
import '../core/theme.dart';
import '../ui/shape_painting.dart';
import 'editor_controller.dart';

/// Desenha grade, folha, objetos, seleção, pré-visualização e indicador de snap.
class CadPainter extends CustomPainter {
  CadPainter({required this.controller, required this.colors}) : super(repaint: controller);

  final EditorController controller;
  final CadColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final c = controller;
    Offset toScreen(Vec2 p) => c.toScreen(p);

    canvas.drawRect(Offset.zero & size, Paint()..color = colors.canvas);
    _paintGrid(canvas, size);
    _paintPage(canvas);

    // Objetos, camada por camada na ordem de criação.
    for (final shape in c.document.visibleShapes) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = layerStrokeWidth(shape.layer)
        ..strokeCap = StrokeCap.round
        ..color = layerColor(colors, shape.layer);
      paintShape(canvas, shape, toScreen, c.scale, paint);
    }

    // Seleção: contorno em destaque e alças nos pontos de captura.
    final selected = c.selected;
    if (selected != null && c.document.layerVisible[selected.layer]) {
      paintShape(
        canvas,
        selected,
        toScreen,
        c.scale,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round
          ..color = colors.accent,
      );
      final fill = Paint()..color = colors.canvas;
      final edge = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = colors.accent;
      for (final p in selected.snapPoints) {
        final rect = Rect.fromCenter(center: toScreen(p), width: 8, height: 8);
        canvas.drawRect(rect, fill);
        canvas.drawRect(rect, edge);
      }
    }

    // Pré-visualização do objeto sendo desenhado.
    final draft = c.draft;
    if (draft != null) {
      paintDashed(
        canvas,
        shapePath(draft, toScreen, c.scale),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = colors.accent,
      );
    }

    // Indicador do ponto de captura.
    final hit = c.snapHit;
    if (hit != null) {
      final center = toScreen(hit);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = colors.accent;
      canvas.drawRect(Rect.fromCenter(center: center, width: 12, height: 12), paint);
      canvas.drawCircle(center, 2, Paint()..color = colors.accent);
    }
  }

  void _paintGrid(Canvas canvas, Size size) {
    final c = controller;
    final step = c.gridStepMm;
    final topLeft = c.toWorld(Offset.zero);
    final bottomRight = c.toWorld(Offset(size.width, size.height));
    final minor = Paint()
      ..color = colors.grid
      ..strokeWidth = 1;
    final major = Paint()
      ..color = colors.gridMajor
      ..strokeWidth = 1;

    final firstX = (topLeft.x / step).floor();
    final lastX = (bottomRight.x / step).ceil();
    for (var i = firstX; i <= lastX; i++) {
      final x = c.offset.dx + i * step * c.scale;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), i % 5 == 0 ? major : minor);
    }

    final firstY = (topLeft.y / step).floor();
    final lastY = (bottomRight.y / step).ceil();
    for (var i = firstY; i <= lastY; i++) {
      final y = c.offset.dy + i * step * c.scale;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), i % 5 == 0 ? major : minor);
    }
  }

  void _paintPage(Canvas canvas) {
    final c = controller;
    final page = c.document.page.size;
    if (page == null) return;
    final rect = Rect.fromPoints(c.toScreen(Vec2.zero), c.toScreen(page));
    paintDashed(
      canvas,
      Path()..addRect(rect),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = colors.accent,
      dash: 8,
      gap: 5,
    );
  }

  @override
  bool shouldRepaint(CadPainter oldDelegate) =>
      oldDelegate.colors != colors || oldDelegate.controller != controller;
}
