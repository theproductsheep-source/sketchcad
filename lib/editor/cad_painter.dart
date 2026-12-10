import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/geometry.dart';
import '../core/theme.dart';
import '../ui/shape_painting.dart';
import 'editor_controller.dart';

/// Desenha grade, folha, objetos, seleção, pré-visualização e indicador de snap.
class CadPainter extends CustomPainter {
  CadPainter({required this.controller, required this.colors, required this.locale})
      : super(repaint: controller);

  final EditorController controller;
  final CadColors colors;
  final String locale;

  @override
  void paint(Canvas canvas, Size size) {
    final c = controller;
    Offset toScreen(Vec2 p) => c.toScreen(p);

    canvas.drawRect(Offset.zero & size, Paint()..color = colors.canvas);
    _paintGrid(canvas, size);
    _paintPage(canvas);

    // Objetos, na ordem de criação.
    final doc = c.document;
    final labeler = dimLabeler(doc.unit, locale);
    for (final shape in doc.visibleShapes) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = shapeWidth(doc, shape)
        ..strokeCap = StrokeCap.round
        ..color = shapeColor(colors, doc, shape);
      drawShape(canvas, shape, toScreen, c.scale, paint, shape.style.dash, labeler: labeler);
    }

    // Seleção: contorno em destaque.
    for (final shape in c.selectedShapes) {
      if (!doc.isLayerVisible(shape.layer)) continue;
      drawShape(
        canvas,
        shape,
        toScreen,
        c.scale,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(shapeWidth(doc, shape) + 0.8, 2.2)
          ..strokeCap = StrokeCap.round
          ..color = colors.accent,
        shape.style.dash,
        labeler: labeler,
      );
    }

    // Alças de edição (só com um objeto selecionado).
    final single = c.selected;
    if (single != null && doc.isLayerVisible(single.layer)) {
      final fill = Paint()..color = colors.canvas;
      final edge = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = colors.accent;
      final handles = single.handles;
      final vertex = c.selectedVertex;
      for (var i = 0; i < handles.length; i++) {
        final center = toScreen(handles[i]);
        final isRound = (single is LineShape && i == 2) ||
            (single is ArcShape && i == 2) ||
            (single is PolylineShape && i >= single.vertexCount) ||
            (single is DimensionShape && i == handles.length - 1 && single.isLinear);
        if (isRound) {
          canvas.drawCircle(center, 4.5, fill);
          canvas.drawCircle(center, 4.5, edge);
        } else {
          final rect = Rect.fromCenter(center: center, width: 9, height: 9);
          canvas.drawRect(rect, vertex == i ? (Paint()..color = colors.accent) : fill);
          canvas.drawRect(rect, edge);
        }
      }
    }

    // Pré-visualização do objeto sendo desenhado.
    final draft = c.draft;
    final draftPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = colors.accent;
    if (draft is DimensionShape) {
      paintShape(canvas, draft, toScreen, c.scale, draftPaint, labeler: labeler);
    } else if (draft != null) {
      paintDashed(canvas, shapePath(draft, toScreen, c.scale), draftPaint);
    }

    // Pontos já clicados (arco, polilinha, cota).
    final dot = Paint()..color = colors.accent;
    for (final p in c.pendingPoints) {
      canvas.drawCircle(toScreen(p), 3.5, dot);
    }

    // Caixa de seleção.
    final marquee = c.marqueeBox;
    if (marquee != null) {
      final rect = Rect.fromPoints(
        toScreen(Vec2(marquee.x, marquee.y)),
        toScreen(Vec2(marquee.right, marquee.bottom)),
      );
      canvas.drawRect(rect, Paint()..color = colors.accentTint);
      final border = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = colors.accent;
      if (c.marqueeCrossing) {
        paintDashed(canvas, Path()..addRect(rect), border, dash: 6, gap: 4);
      } else {
        canvas.drawRect(rect, border);
      }
    }

    // Indicador do ponto de captura.
    final hit = c.snapHit;
    if (hit != null) _paintSnapMarker(canvas, toScreen(hit), c.snapKind);
  }

  void _paintSnapMarker(Canvas canvas, Offset center, SnapKind? kind) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = colors.accent;
    switch (kind) {
      case SnapKind.midpoint:
        final path = Path()
          ..moveTo(center.dx, center.dy - 7)
          ..lineTo(center.dx + 7, center.dy + 6)
          ..lineTo(center.dx - 7, center.dy + 6)
          ..close();
        canvas.drawPath(path, paint);
      case SnapKind.center:
        canvas.drawCircle(center, 7, paint);
        canvas.drawCircle(center, 1.8, Paint()..color = colors.accent);
      case SnapKind.intersection:
        canvas.drawLine(center + const Offset(-6, -6), center + const Offset(6, 6), paint);
        canvas.drawLine(center + const Offset(-6, 6), center + const Offset(6, -6), paint);
      case SnapKind.endpoint || null:
        canvas.drawRect(Rect.fromCenter(center: center, width: 12, height: 12), paint);
        canvas.drawCircle(center, 2, Paint()..color = colors.accent);
    }
  }

  void _paintGrid(Canvas canvas, Size size) {
    final c = controller;
    var step = c.gridStepMm;
    if (step * c.scale < 5) step = c.autoGridStepMm; // grade fixa densa demais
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
      oldDelegate.colors != colors ||
      oldDelegate.controller != controller ||
      oldDelegate.locale != locale;
}
