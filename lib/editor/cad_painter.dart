import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/geometry.dart';
import '../core/perspective.dart';
import '../core/theme.dart';
import '../ui/shape_painting.dart';
import 'editor_controller.dart';

/// Desenha grade, folha, objetos, seleção, pré-visualização e indicador de snap.
class CadPainter extends CustomPainter {
  CadPainter({
    required this.controller,
    required this.colors,
    required this.locale,
    this.touch = false,
  }) : super(repaint: controller);

  final EditorController controller;
  final CadColors colors;
  final String locale;

  /// Alças maiores e redondas, para o dedo.
  final bool touch;

  @override
  void paint(Canvas canvas, Size size) {
    final c = controller;
    Offset toScreen(Vec2 p) => c.toScreen(p);

    canvas.drawRect(Offset.zero & size, Paint()..color = colors.canvas);
    if (c.showGrid) _paintGrid(canvas, size);
    _paintPage(canvas);
    _paintPerspective(canvas, toScreen);

    // Objetos, na ordem de criação.
    final doc = c.document;
    final labeler = dimLabeler(doc.unit, locale);
    final xfPreview = c.transformPreview;
    // Movendo sem manter o original: o original fica apagado sob a prévia.
    final dimOriginals = xfPreview.isNotEmpty && c.tool != Tool.paste && !c.keepsOriginal;
    for (final shape in doc.visibleShapes) {
      final faded = dimOriginals && c.isSelected(shape.id);
      final color = shapeColor(colors, doc, shape);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = shapeWidth(doc, shape)
        ..strokeCap = StrokeCap.round
        ..color = faded ? color.withValues(alpha: color.a * 0.3) : color;
      drawShape(canvas, shape, toScreen, c.scale, paint, shape.style.dash, labeler: labeler);
    }

    // Seleção: contorno em destaque e, nas formas fechadas, um fundo leve.
    final tint = Paint()..color = colors.accentTint;
    for (final shape in dimOriginals ? const <Shape>[] : c.selectedShapes) {
      if (!doc.isLayerVisible(shape.layer)) continue;
      final closed = shape is RectShape ||
          shape is CircleShape ||
          (shape is PolylineShape && shape.closed);
      if (closed) canvas.drawPath(shapePath(shape, toScreen, c.scale), tint);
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
        final inside = vertex == i ? (Paint()..color = colors.accent) : fill;
        if (touch || isRound) {
          final radius = !touch
              ? 4.5
              : isRound
                  ? 5.0
                  : 7.0;
          canvas.drawCircle(center, radius, inside);
          canvas.drawCircle(center, radius, edge);
        } else {
          final rect = Rect.fromCenter(center: center, width: 8, height: 8);
          canvas.drawRect(rect, inside);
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
    if (draft is FreehandShape) {
      paintFreehand(canvas, draft, toScreen, draftPaint..strokeWidth = c.brushWidthPx);
    } else if (draft is DimensionShape) {
      paintShape(canvas, draft, toScreen, c.scale, draftPaint, labeler: labeler);
    } else if (draft != null) {
      paintDashed(canvas, shapePath(draft, toScreen, c.scale), draftPaint);
    }

    // Prévia de mover, copiar, girar, espelhar, escalar e colar.
    if (xfPreview.isNotEmpty) {
      final ghost = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..color = colors.accent;
      for (final shape in xfPreview) {
        drawShape(canvas, shape, toScreen, c.scale, ghost, shape.style.dash, labeler: labeler);
      }
    }
    final base = c.transformBase;
    if (base != null) {
      final b = toScreen(base);
      final cur = c.cursor;
      if (cur != null) {
        final rubber = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = colors.accent;
        paintDashed(canvas, Path()..moveTo(b.dx, b.dy)..lineTo(toScreen(cur).dx, toScreen(cur).dy), rubber);
      }
      canvas.drawCircle(b, 4, Paint()..color = colors.accent);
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

  static const _perspColors = <PerspectivePlane, Color>{
    PerspectivePlane.left: Color(0xFF378ADD),
    PerspectivePlane.front: Color(0xFF378ADD),
    PerspectivePlane.right: Color(0xFFEF9F27),
    PerspectivePlane.depth: Color(0xFFEF9F27),
    PerspectivePlane.floor: Color(0xFF639922),
    PerspectivePlane.horizon: Color(0xFF8A8F98),
  };

  /// Grade de perspectiva (guia) e, com a ferramenta Perspectiva, as alças.
  void _paintPerspective(Canvas canvas, Offset Function(Vec2) toScreen) {
    final grid = controller.document.perspective;
    if (grid == null || !grid.visible) return;
    final size = controller.viewSize;
    final view = Offset.zero & (size.isEmpty ? const Size(4000, 4000) : size);
    final paints = {
      for (final e in _perspColors.entries)
        e.key: Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = e.key == PerspectivePlane.horizon ? 1.2 : 0.8
          ..color = e.value.withValues(alpha: e.key == PerspectivePlane.horizon ? 0.9 : 0.55),
    };
    canvas.save();
    canvas.clipRect(view);
    for (final line in grid.lines()) {
      final a = toScreen(line.a);
      final b = toScreen(line.b);
      // Linhas muito fora da tela só custam tempo.
      if ((a.dx < view.left - 5000 && b.dx < view.left - 5000) ||
          (a.dx > view.right + 5000 && b.dx > view.right + 5000)) {
        continue;
      }
      canvas.drawLine(a, b, paints[line.plane]!);
    }
    canvas.restore();

    if (controller.tool != Tool.perspective) return;
    final fill = Paint()..color = colors.canvas;
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = colors.accent;
    for (final entry in grid.handles().entries) {
      final center = toScreen(entry.value);
      if (entry.key == PerspectiveHandle.vpLeft || entry.key == PerspectiveHandle.vpRight) {
        // Pontos de fuga: círculo com cruz.
        canvas.drawCircle(center, 7, fill);
        canvas.drawCircle(center, 7, edge);
        canvas.drawLine(center + const Offset(-4, 0), center + const Offset(4, 0), edge);
        canvas.drawLine(center + const Offset(0, -4), center + const Offset(0, 4), edge);
      } else {
        final rect = Rect.fromCenter(center: center, width: 10, height: 10);
        canvas.drawRect(rect, fill);
        canvas.drawRect(rect, edge);
      }
    }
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
      case SnapKind.perspective:
        final diamond = Path()
          ..moveTo(center.dx, center.dy - 7)
          ..lineTo(center.dx + 7, center.dy)
          ..lineTo(center.dx, center.dy + 7)
          ..lineTo(center.dx - 7, center.dy)
          ..close();
        canvas.drawPath(diamond, paint);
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
      oldDelegate.locale != locale ||
      oldDelegate.touch != touch;
}
