import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../core/theme.dart';
import 'editor_controller.dart';

/// Moldura com régua horizontal e vertical em volta do canvas. As marcações
/// seguem a unidade do desenho (mm, cm ou m) e o zoom.
class RulerFrame extends StatelessWidget {
  const RulerFrame({super.key, required this.controller, required this.child});

  static const thickness = 22.0;

  final EditorController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final show = controller.showRulers;
        final inset = show ? thickness : 0.0;
        return Stack(
          children: [
            // O canvas fica sempre na mesma posição da árvore, para não perder o estado.
            Positioned(left: inset, top: inset, right: 0, bottom: 0, child: child),
            if (show) ...[
              Positioned(
                left: 0,
                top: 0,
                width: thickness,
                height: thickness,
                child: ColoredBox(color: c.panel),
              ),
              Positioned(
                left: thickness,
                top: 0,
                right: 0,
                height: thickness,
                child: ClipRect(
                  child: CustomPaint(
                    painter: _RulerPainter(controller, c, locale, horizontal: true),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                top: thickness,
                width: thickness,
                bottom: 0,
                child: ClipRect(
                  child: CustomPaint(
                    painter: _RulerPainter(controller, c, locale, horizontal: false),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _RulerPainter extends CustomPainter {
  _RulerPainter(this.controller, this.colors, this.locale, {required this.horizontal})
      : super(repaint: controller);

  final EditorController controller;
  final CadColors colors;
  final String locale;
  final bool horizontal;

  @override
  void paint(Canvas canvas, Size size) {
    final c = controller;
    final unit = c.document.unit;
    final length = horizontal ? size.width : size.height;
    final cross = horizontal ? size.height : size.width;

    canvas.drawRect(Offset.zero & size, Paint()..color = colors.panel);
    final border = Paint()
      ..color = colors.line
      ..strokeWidth = 1;
    if (horizontal) {
      canvas.drawLine(Offset(0, size.height - 0.5), Offset(size.width, size.height - 0.5), border);
    } else {
      canvas.drawLine(Offset(size.width - 0.5, 0), Offset(size.width - 0.5, size.height), border);
    }

    // Passo principal: o menor 1, 2 ou 5 × 10ⁿ (na unidade do desenho) com
    // pelo menos ~70 px entre marcações numeradas.
    final mmPerUnit = unit.toMm(1);
    final pxPerUnit = c.scale * mmPerUnit;
    final rawStep = 70 / pxPerUnit;
    final exponent = (math.log(rawStep) / math.ln10).floor();
    final base = math.pow(10, exponent).toDouble();
    var step = base * 10;
    for (final m in const [1.0, 2.0, 5.0, 10.0]) {
      if (m * base >= rawStep) {
        step = m * base;
        break;
      }
    }
    final mantissa = (step / base).round();
    final subdivisions = mantissa == 2 ? 4 : 5;
    final minor = step / subdivisions;
    final stepExp = (math.log(step) / math.ln10).floor();
    final decimals = math.max(0, -stepExp);
    final format = NumberFormat.decimalPatternDigits(locale: locale, decimalDigits: decimals);
    format.turnOffGrouping();

    final origin = horizontal ? c.offset.dx : c.offset.dy;
    final startUnits = (0 - origin) / pxPerUnit;
    final endUnits = (length - origin) / pxPerUnit;
    final first = (startUnits / minor).floor();
    final last = (endUnits / minor).ceil();

    final tick = Paint()
      ..color = colors.muted
      ..strokeWidth = 1;
    final textStyle = TextStyle(fontFamily: uiFont, fontSize: 10, color: colors.muted);

    for (var i = first; i <= last; i++) {
      final pos = origin + i * minor * pxPerUnit;
      if (pos < -1 || pos > length + 1) continue;
      final major = i % subdivisions == 0;
      final len = major ? 8.0 : 4.0;
      if (horizontal) {
        canvas.drawLine(Offset(pos, cross - len), Offset(pos, cross), tick);
      } else {
        canvas.drawLine(Offset(cross - len, pos), Offset(cross, pos), tick);
      }
      if (major) {
        final value = i * minor;
        final text = format.format(value.abs() < minor / 2 ? 0 : value);
        final tp = TextPainter(
          text: TextSpan(text: text, style: textStyle),
          textDirection: TextDirection.ltr,
        )..layout();
        if (horizontal) {
          tp.paint(canvas, Offset(pos + 3, 2));
        } else {
          canvas.save();
          canvas.translate(cross - 2, pos + 3);
          canvas.rotate(math.pi / 2);
          tp.paint(canvas, Offset.zero);
          canvas.restore();
        }
      }
    }

    // Marca da posição do cursor.
    final cursor = c.cursor;
    if (cursor != null) {
      final pos = horizontal ? c.toScreen(cursor).dx : c.toScreen(cursor).dy;
      final mark = Paint()
        ..color = colors.accent
        ..strokeWidth = 1.5;
      if (horizontal) {
        canvas.drawLine(Offset(pos, 0), Offset(pos, cross), mark);
      } else {
        canvas.drawLine(Offset(0, pos), Offset(cross, pos), mark);
      }
    }
  }

  @override
  bool shouldRepaint(_RulerPainter old) =>
      old.colors != colors || old.locale != locale || old.horizontal != horizontal;
}
