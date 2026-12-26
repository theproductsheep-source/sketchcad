import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle, TextDirection, TextAlign;

import '../core/exporters.dart';
import '../core/geometry.dart';

/// Maior lado permitido para o PNG, em pixels.
const maxPngSide = 8192;

class PngTooLargeException implements Exception {
  const PngTooLargeException(this.width, this.height);

  final int width;
  final int height;

  @override
  String toString() => 'PngTooLargeException: ${width}x$height > $maxPngSide';
}

/// Tamanho do PNG (em pixels) para o desenho exportado em [scale]x.
/// 1x = 96 dpi.
(int, int) pngSize(ExportContext ctx, int scale) {
  final box = ctx.bounds ?? const BBox(0, 0, 100, 100);
  final margin = math.max(5.0, math.max(box.width, box.height) * 0.03);
  const pxPerMm = 96 / 25.4;
  final w = ((box.width + 2 * margin) * pxPerMm * scale).ceil();
  final h = ((box.height + 2 * margin) * pxPerMm * scale).ceil();
  return (math.max(w, 1), math.max(h, 1));
}

/// Desenha o desenho num PNG e devolve os bytes.
Future<Uint8List> renderPng(ExportContext ctx, {List<Segment> extraGuides = const []}) async {
  final scale = ctx.options.pngScale;
  final (w, h) = pngSize(ctx, scale);
  if (w > maxPngSide || h > maxPngSide) throw PngTooLargeException(w, h);

  final box = ctx.bounds ?? const BBox(0, 0, 100, 100);
  final margin = math.max(5.0, math.max(box.width, box.height) * 0.03);
  const pxPerMm = 96 / 25.4;
  final k = pxPerMm * scale; // pixels de imagem por mm

  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  if (!ctx.options.transparent) {
    canvas.drawRect(
      ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      ui.Paint()..color = const ui.Color(0xFFFFFFFF),
    );
  }
  canvas.scale(k, k);
  canvas.translate(-(box.x - margin), -(box.y - margin));

  final keep = ctx.options.keepLayers;
  for (final s in ctx.shapes) {
    final argb = keep ? exportColor(ctx.doc, s) : 0xFF1B1F2A;
    final color = ui.Color(argb);
    final width = exportWidthPx(ctx.doc, s) * pxToMm;
    final stroke = ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeCap = ui.StrokeCap.round
      ..strokeJoin = ui.StrokeJoin.round
      ..strokeWidth = width
      ..color = color
      ..isAntiAlias = true;
    _paint(canvas, ctx, s, stroke, color, width);
  }

  if (extraGuides.isNotEmpty) {
    final p = ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 0.15
      ..color = const ui.Color(0xB3378ADD);
    for (final seg in extraGuides) {
      canvas.drawLine(_o(seg.$1), _o(seg.$2), p);
    }
  }

  final picture = recorder.endRecording();
  final image = await picture.toImage(w, h);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  if (data == null) throw StateError('Falha ao gerar o PNG');
  return data.buffer.asUint8List();
}

ui.Offset _o(Vec2 v) => ui.Offset(v.x, v.y);

void _paint(
  ui.Canvas canvas,
  ExportContext ctx,
  Shape s,
  ui.Paint stroke,
  ui.Color color,
  double width,
) {
  switch (s) {
    case LineShape l:
      _drawPath(canvas, ui.Path()..moveTo(l.a.x, l.a.y)..lineTo(l.b.x, l.b.y), stroke, s.style.dash, width);
    case RectShape r:
      _drawPath(
        canvas,
        ui.Path()..addPolygon([for (final p in r.corners) ui.Offset(p.x, p.y)], true),
        stroke,
        s.style.dash,
        width,
      );
    case CircleShape c:
      _drawPath(
        canvas,
        ui.Path()..addOval(ui.Rect.fromCircle(center: _o(c.center), radius: c.radius)),
        stroke,
        s.style.dash,
        width,
      );
    case ArcShape a:
      // Nosso ângulo cresce no sentido anti-horário da tela; o da tela, no horário.
      final path = ui.Path()
        ..addArc(ui.Rect.fromCircle(center: _o(a.center), radius: a.radius), -a.start, -a.sweep);
      _drawPath(canvas, path, stroke, s.style.dash, width);
    case PolylineShape p:
      final path = ui.Path()..moveTo(p.points.first.x, p.points.first.y);
      for (final v in p.points.skip(1)) {
        path.lineTo(v.x, v.y);
      }
      if (p.closed) path.close();
      _drawPath(canvas, path, stroke, s.style.dash, width);
    case FreehandShape free:
      final pts = free.points;
      if (pts.length == 1) {
        canvas.drawCircle(_o(pts.first), width / 2, ui.Paint()..color = color);
        break;
      }
      if (s.style.dash != LineDash.solid) {
        final path = ui.Path()..moveTo(pts.first.x, pts.first.y);
        for (final v in pts.skip(1)) {
          path.lineTo(v.x, v.y);
        }
        _drawPath(canvas, path, stroke, s.style.dash, width);
        break;
      }
      final base = exportWidthPx(ctx.doc, s) * pxToMm;
      for (var i = 0; i + 1 < pts.length; i++) {
        stroke.strokeWidth = base * (free.factorAt(i) + free.factorAt(i + 1)) / 2;
        canvas.drawLine(_o(pts[i]), _o(pts[i + 1]), stroke);
      }
    case DimensionShape d:
      final g = d.geometry;
      final lines = ui.Path();
      for (final seg in g.lines) {
        lines
          ..moveTo(seg.$1.x, seg.$1.y)
          ..lineTo(seg.$2.x, seg.$2.y);
      }
      canvas.drawPath(lines, stroke);
      final fill = ui.Paint()
        ..style = ui.PaintingStyle.fill
        ..color = color;
      for (final arrow in g.arrows) {
        final head = arrowHead(arrow);
        canvas.drawPath(
          ui.Path()
            ..moveTo(head[0].x, head[0].y)
            ..lineTo(head[1].x, head[1].y)
            ..lineTo(head[2].x, head[2].y)
            ..close(),
          fill,
        );
      }
      final tp = TextPainter(
        text: TextSpan(
          text: ctx.dimText(d),
          style: TextStyle(color: color, fontSize: d.textSize * pxToMm),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      )..layout();
      final c = dimensionTextCenter(d);
      canvas.save();
      canvas.translate(c.x, c.y);
      canvas.rotate(g.textAngle);
      tp.paint(canvas, ui.Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
  }
}

void _drawPath(ui.Canvas canvas, ui.Path path, ui.Paint paint, LineDash dash, double width) {
  if (dash == LineDash.solid) {
    canvas.drawPath(path, paint);
    return;
  }
  final on = dash == LineDash.dashed ? 9 * pxToMm : 0.01;
  final off = dash == LineDash.dashed ? 5 * pxToMm : math.max(width * 2, 4 * pxToMm);
  for (final metric in path.computeMetrics()) {
    var d = 0.0;
    while (d < metric.length) {
      final end = math.min(d + on, metric.length);
      canvas.drawPath(metric.extractPath(d, end), paint);
      d += on + off;
    }
  }
}
