import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../core/document.dart';
import '../core/geometry.dart';
import '../core/theme.dart';
import '../core/units.dart';
import '../l10n/app_localizations.dart';
import '../ui/adaptive.dart';
import '../ui/color_swatches.dart';
import '../ui/controls.dart';
import '../ui/labels.dart';
import '../ui/shape_painting.dart';
import '../ui/sk_icons.dart';
import 'editor_controller.dart';
import 'layers.dart';
import 'snap_options.dart';

// ------------------------------------------------------------------- geometria

/// Um campo da geometria de um objeto.
class GeometryField {
  const GeometryField(this.child, {this.wide = false, this.main = false});

  final Widget child;

  /// Ocupa a linha inteira (rótulo longo ou texto só de leitura).
  final bool wide;

  /// Aparece também na faixa de ferramentas, na aba do objeto.
  final bool main;
}

/// Campos editáveis da geometria de [shape], e as informações só de leitura.
List<GeometryField> geometryFields(
  BuildContext context,
  EditorController controller,
  Shape shape,
) {
  final l = AppLocalizations.of(context)!;
  final locale = Localizations.localeOf(context).toLanguageTag();
  final unit = controller.document.unit;

  GeometryField length(
    String id,
    String label,
    double mm,
    Shape Function(double) rebuild, {
    bool main = false,
    bool wide = false,
  }) =>
      GeometryField(
        NumField(
          key: ValueKey('${shape.id}-$id'),
          label: label,
          text: LengthUnit.trimZeros(unit.formatPlain(mm, locale)),
          onCommit: (text) {
            final value = unit.parse(text, locale);
            if (value == null) return false;
            final edited = rebuild(value);
            if (edited.isDegenerate) return false;
            controller.updateShape(edited);
            return true;
          },
        ),
        main: main,
        wide: wide,
      );

  GeometryField angle(
    String id,
    String label,
    double deg,
    Shape Function(double) rebuild, {
    bool main = false,
    bool wide = false,
  }) =>
      GeometryField(
        NumField(
          key: ValueKey('${shape.id}-$id'),
          label: label,
          text: LengthUnit.trimZeros(_formatAngle(deg, locale)),
          suffix: '°',
          onCommit: (text) {
            final value = LengthUnit.parseNumber(text);
            if (value == null) return false;
            controller.updateShape(rebuild(value));
            return true;
          },
        ),
        main: main,
        wide: wide,
      );

  GeometryField info(String label, String value) =>
      GeometryField(InfoRow(label: label, value: value), wide: true);

  switch (shape) {
    case LineShape line:
      LineShape polar(double len, double degrees) {
        final rad = degrees * math.pi / 180;
        return line.withPoints(
          line.a,
          Vec2(line.a.x + len * math.cos(rad), line.a.y - len * math.sin(rad)),
        );
      }

      return [
        length('x1', 'X1', line.a.x, (v) => line.withPoints(Vec2(v, line.a.y), line.b)),
        length('y1', 'Y1', line.a.y, (v) => line.withPoints(Vec2(line.a.x, v), line.b)),
        length('x2', 'X2', line.b.x, (v) => line.withPoints(line.a, Vec2(v, line.b.y))),
        length('y2', 'Y2', line.b.y, (v) => line.withPoints(line.a, Vec2(line.b.x, v))),
        length('len', l.length, line.length, (v) => polar(math.max(v, 0), line.angleDegrees),
            main: true, wide: true),
        angle('ang', l.angle, line.angleDegrees, (deg) => polar(line.length, deg),
            main: true, wide: true),
      ];
    case RectShape rect:
      RectShape copy({Vec2? origin, double? width, double? height}) =>
          rect.copyRect(origin: origin, width: width, height: height);
      // Mudar o ângulo gira o retângulo em torno do próprio centro.
      RectShape turn(double deg) {
        final a = deg * math.pi / 180;
        final c = rect.center;
        return rect.copyRect(
          origin: c - rotateVec(Vec2(rect.width / 2, rect.height / 2), a),
          angle: a,
        );
      }

      return [
        length('x', 'X', rect.origin.x, (v) => copy(origin: Vec2(v, rect.origin.y))),
        length('y', 'Y', rect.origin.y, (v) => copy(origin: Vec2(rect.origin.x, v))),
        length('w', l.width, rect.width, (v) => copy(width: math.max(v, 0.0)), main: true),
        length('h', l.height, rect.height, (v) => copy(height: math.max(v, 0.0)), main: true),
        angle('rot', l.angle, rect.angleDegrees, turn, main: true, wide: true),
      ];
    case CircleShape circle:
      CircleShape copy({Vec2? center, double? radius}) => CircleShape(
            id: circle.id,
            layer: circle.layer,
            style: circle.style,
            center: center ?? circle.center,
            radius: radius ?? circle.radius,
          );
      return [
        length('cx', l.centerX, circle.center.x, (v) => copy(center: Vec2(v, circle.center.y))),
        length('cy', l.centerY, circle.center.y, (v) => copy(center: Vec2(circle.center.x, v))),
        length('r', l.radius, circle.radius, (v) => copy(radius: math.max(v, 0.0)), main: true),
        length('d', l.diameter, circle.radius * 2, (v) => copy(radius: math.max(v, 0.0) / 2),
            main: true),
      ];
    case ArcShape arc:
      double deg(double rad) => normalizeAngle(rad) * 180 / math.pi;
      return [
        length('cx', l.centerX, arc.center.x,
            (v) => arc.withParams(center: Vec2(v, arc.center.y))),
        length('cy', l.centerY, arc.center.y,
            (v) => arc.withParams(center: Vec2(arc.center.x, v))),
        length('r', l.radius, arc.radius, (v) => arc.withParams(radius: math.max(v, 1e-6)),
            main: true, wide: true),
        angle('a0', l.propStartAngle, deg(arc.start),
            (d) => arc.withParams(start: normalizeAngle(d * math.pi / 180)),
            wide: true),
        angle('a1', l.propEndAngle, deg(arc.end),
            (d) => arc.withParams(end: normalizeAngle(d * math.pi / 180)),
            wide: true),
        info(l.propArcLength, unit.format(arc.length, locale)),
      ];
    case FreehandShape free:
      return [
        info(l.propVertices, '${free.points.length}'),
        info(l.propTotalLength, unit.format(free.length, locale)),
      ];
    case PolylineShape poly:
      return [
        info(l.propVertices, '${poly.vertexCount}'),
        info(l.propTotalLength, unit.format(poly.length, locale)),
        info(l.propKind, poly.closed ? l.propClosed : l.propOpen),
        GeometryField(
          OutlinedButton(
            onPressed: poly.closed || poly.vertexCount >= 3
                ? () => controller.updateShape(poly.withPoints(poly.points, closed: !poly.closed))
                : null,
            child: Text(poly.closed ? l.propOpenToggle : l.propCloseToggle),
          ),
          wide: true,
        ),
      ];
    case DimensionShape dim:
      final label = dimLabeler(unit, locale);
      return [
        info(l.propKind, dimKindLabel(l, dim.dimKind)),
        info(l.propMeasured, label(dim.copyDim(clearText: true))),
        GeometryField(
          NumField(
            key: ValueKey('${shape.id}-txt'),
            label: l.propDimText,
            numeric: false,
            text: dim.text ?? '',
            onCommit: (text) {
              final clean = text.trim();
              controller.updateShape(
                clean.isEmpty ? dim.copyDim(clearText: true) : dim.copyDim(text: clean),
              );
              return true;
            },
          ),
          wide: true,
        ),
        GeometryField(
          NumField(
            key: ValueKey('${shape.id}-dec'),
            label: l.propDecimals,
            text: '${dim.decimals}',
            onCommit: (text) {
              final v = LengthUnit.parseNumber(text);
              if (v == null) return false;
              controller.updateShape(dim.copyDim(decimals: v.round().clamp(0, 6).toInt()));
              return true;
            },
          ),
          wide: true,
        ),
        GeometryField(
          NumField(
            key: ValueKey('${shape.id}-ts'),
            label: l.propTextSize,
            text: '${dim.textSize.round()}',
            suffix: 'px',
            onCommit: (text) {
              final v = LengthUnit.parseNumber(text);
              if (v == null || v < 6) return false;
              controller.updateShape(dim.copyDim(textSize: v.clamp(6, 72).toDouble()));
              return true;
            },
          ),
          wide: true,
        ),
        if (dim.isLinear)
          length('off', l.propDimDistance, dim.offsetDistance, dim.withOffsetDistance, wide: true),
      ];
  }
}

String _formatAngle(double degrees, String locale) {
  final format = NumberFormat.decimalPatternDigits(locale: locale, decimalDigits: 1);
  format.turnOffGrouping();
  return format.format(degrees);
}

/// Campos em duas colunas; os largos ocupam a linha inteira.
class _FieldGrid extends StatelessWidget {
  const _FieldGrid({required this.fields});

  final List<GeometryField> fields;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < fields.length; i++) {
      final pair = !fields[i].wide && i + 1 < fields.length && !fields[i + 1].wide;
      rows.add(
        pair
            ? Row(
                children: [
                  Expanded(child: fields[i].child),
                  const SizedBox(width: 8),
                  Expanded(child: fields[i + 1].child),
                ],
              )
            : fields[i].child,
      );
      if (pair) i++;
    }
    return _Spaced(rows);
  }
}

/// Coluna com 8 px entre os itens.
class _Spaced extends StatelessWidget {
  const _Spaced(this.children);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) const SizedBox(height: 8),
            child,
          ],
        ],
      );
}

/// Linha só de leitura (rótulo e valor).
class InfoRow extends StatelessWidget {
  const InfoRow({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SkText.label.copyWith(color: CadColors.of(context).muted),
              ),
            ),
            const SizedBox(width: 8),
            Text(value),
          ],
        ),
      );
}

/// Campo que aplica o valor ao sair dele ou ao apertar Enter. O rótulo fica
/// dentro da caixa, à esquerda.
class NumField extends StatefulWidget {
  const NumField({
    super.key,
    this.label,
    required this.text,
    required this.onCommit,
    this.suffix,
    this.numeric = true,
  });

  final String? label;

  /// Teclado numérico (padrão) ou de texto.
  final bool numeric;

  /// Valor atual já formatado.
  final String text;
  final String? suffix;

  /// Recebe o texto digitado; devolve falso se for inválido (o campo volta
  /// ao valor anterior).
  final bool Function(String text) onCommit;

  @override
  State<NumField> createState() => _NumFieldState();
}

class _NumFieldState extends State<NumField> {
  late final TextEditingController _controller = TextEditingController(text: widget.text);
  late final FocusNode _focus = FocusNode()..addListener(_onFocus);
  bool _sync = false;

  void _onFocus() {
    setState(() {});
    if (_focus.hasFocus) {
      _controller.selection = TextSelection(baseOffset: 0, extentOffset: _controller.text.length);
    } else {
      _commit();
    }
  }

  void _commit() {
    final typed = _controller.text;
    if (typed == widget.text) return;
    if (widget.onCommit(typed)) {
      _sync = true;
    } else {
      _controller.text = widget.text;
    }
  }

  @override
  void didUpdateWidget(NumField old) {
    super.didUpdateWidget(old);
    if ((!_focus.hasFocus || _sync) && _controller.text != widget.text) {
      _controller.text = widget.text;
    }
    _sync = false;
  }

  @override
  void dispose() {
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    final height = UiMetrics.of(context).control;
    final focused = _focus.hasFocus;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _focus.requestFocus,
      child: Container(
        height: height,
        padding: EdgeInsets.symmetric(horizontal: height > 40 ? 12 : 8),
        decoration: BoxDecoration(
          color: c.bg,
          borderRadius: BorderRadius.circular(controlRadius),
          border: Border.all(color: c.line),
        ),
        foregroundDecoration: focused
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(controlRadius),
                border: Border.all(color: c.accent, width: 2),
              )
            : null,
        child: LayoutBuilder(
          builder: (context, box) => Row(
            children: [
              if (widget.label != null)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  // Rótulo comprido encolhe com reticências; o valor sempre aparece.
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: math.max(box.maxWidth - 36, 0)),
                    child: Text(
                      widget.label!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SkText.label.copyWith(color: c.muted),
                    ),
                  ),
                ),
              Expanded(
                child: TextField(
                  controller: _controller,
                  focusNode: _focus,
                  style: SkText.body,
                  maxLines: 1,
                  keyboardType: widget.numeric
                      ? const TextInputType.numberWithOptions(decimal: true, signed: true)
                      : TextInputType.text,
                  decoration: bareDecoration(),
                  onSubmitted: (_) => _commit(),
                  onTapOutside: (_) => _focus.unfocus(),
                ),
              ),
              if (widget.suffix != null)
                Text(widget.suffix!, style: SkText.body.copyWith(color: c.muted)),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------- estilo

/// Aparência que os controles de estilo mostram: a comum aos objetos
/// selecionados ou, sem seleção, a do próximo objeto.
class _CurrentStyle {
  _CurrentStyle(EditorController c)
      : shapes = c.selectedShapes,
        _controller = c;

  final EditorController _controller;
  final List<Shape> shapes;

  bool get forNext => shapes.isEmpty;
  ShapeStyle get _next => _controller.nextStyle;
  Tool get _tool => _controller.tool;
  Layer get _activeLayer => _controller.document.layers[_controller.activeLayer];

  /// As cotas são sempre contínuas.
  bool get canDash => !(forNext && _tool == Tool.dim);

  bool get autoColor =>
      forNext ? _next.color == null : shapes.every((s) => s.style.color == null);

  int? get customColor {
    if (forNext) return _next.color;
    final first = shapes.first.style.color;
    return shapes.every((s) => s.style.color == first) ? first : null;
  }

  bool get mixedColor => !autoColor && customColor == null;

  Color shownColor(CadColors colors) {
    if (!forNext) return shapeColor(colors, _controller.document, shapes.first);
    final custom = _next.color;
    if (custom != null) return Color(custom);
    return _tool == Tool.dim ? dimensionColor : layerBaseColor(colors, _activeLayer);
  }

  bool get autoWidth => shapes.every((s) => s.style.width == null);

  /// Espessura em px; nula quando os objetos têm valores diferentes.
  double? get width {
    if (forNext) {
      if (_tool == Tool.brush) return _controller.brushWidthPx;
      return _next.width ??
          (_tool == Tool.dim ? dimensionWidth : layerDefaultWidth(_activeLayer));
    }
    final widths = {for (final s in shapes) shapeWidth(_controller.document, s)};
    return widths.length == 1 ? widths.first : null;
  }

  /// Espessura para o campo; vazia quando os objetos têm valores diferentes.
  String widthText(String locale) {
    final value = width;
    if (value == null) return '';
    final format = NumberFormat.decimalPatternDigits(locale: locale, decimalDigits: 1);
    return LengthUnit.trimZeros(format.format(value));
  }

  LineDash? get dash {
    if (!canDash) return LineDash.solid;
    if (forNext) return _next.dash;
    final first = shapes.first.style.dash;
    return shapes.every((s) => s.style.dash == first) ? first : null;
  }
}

/// Nome do grupo de estilo: diz se ele vale para a seleção ou para o que
/// ainda vai ser desenhado.
String styleTitle(AppLocalizations l, EditorController c) =>
    c.selectionCount == 0 ? l.styleNext : l.style;

/// Automática, cor atual (abre as cores prontas) e cor personalizada.
class StyleColorDots extends StatelessWidget {
  const StyleColorDots({super.key, required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    final style = _CurrentStyle(controller);
    final touch = formFactor(context).touch;
    void apply(int? color) => controller.setStyle(color: color, resetColor: color == null);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ColorDot(
          tooltip: l.colorAutoLayer,
          selected: style.autoColor,
          touch: touch,
          icon: SkIcon.colorNone,
          onTap: () => apply(null),
        ),
        ColorDot(
          tooltip: l.colorPick,
          selected: !style.autoColor,
          touch: touch,
          color: style.mixedColor ? c.muted : style.shownColor(c),
          onTap: () => showDialog<void>(
                    context: context,
                    builder: (dialogContext) => SkDialog(
                      title: l.colorPick,
                      width: 340,
                      child: ColorSwatches(
                        value: style.customColor,
                        mixed: style.mixedColor,
                        autoLabel: l.colorAutoLayer,
                        onChanged: (v) {
                          apply(v);
                          Navigator.pop(dialogContext);
                        },
                      ),
                    ),
                  ),
        ),
        ColorDot(
          tooltip: l.colorCustom,
          selected: false,
          touch: touch,
          icon: SkIcon.colorCustom,
          onTap: () async {
                  final picked = await showHexColorDialog(context, initial: style.customColor);
                  if (picked != null) apply(picked);
                },
        ),
      ],
    );
  }
}

/// Espessura do traço em px. Em branco volta à espessura da camada (no Pincel,
/// à do próprio pincel).
class StyleWidthField extends StatelessWidget {
  const StyleWidthField({super.key, required this.controller, this.label});

  final EditorController controller;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    final style = _CurrentStyle(controller);
    return NumField(
        key: ValueKey('width-${style.forNext ? controller.tool.name : controller.selectedIds.join()}'),
        label: label,
        text: style.widthText(locale),
        onCommit: (text) {
          if (text.trim().isEmpty) {
            controller.setStyle(resetWidth: true);
            return true;
          }
          final v = LengthUnit.parseNumber(text);
          if (v == null || v <= 0) return false;
          controller.setStyle(width: v.clamp(0.5, 20).toDouble());
          return true;
        },
    );
  }
}

/// Contínuo, tracejado ou pontilhado.
class StyleDashSelect extends StatelessWidget {
  const StyleDashSelect({super.key, required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final style = _CurrentStyle(controller);
    return SkSelect<LineDash>(
      tooltip: l.lineStyle,
      value: style.dash,
      placeholder: l.mixedValues,
      options: {for (final d in LineDash.values) d: dashLabel(l, d)},
      onChanged: style.canDash ? (d) => controller.setStyle(dash: d) : null,
    );
  }
}

/// O estilo num botão só, para a faixa do tablet e das janelas estreitas: um
/// resumo da cor, do traço e da espessura, que abre os três ajustes.
class StyleButton extends StatelessWidget {
  const StyleButton({super.key, required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    final style = _CurrentStyle(controller);
    final color = style.mixedColor ? c.muted : style.shownColor(c);
    final height = UiMetrics.of(context).control;
    return Tooltip(
      message: styleTitle(l, controller),
      child: Semantics(
        button: true,
        child: Material(
          color: c.bg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(controlRadius),
            side: BorderSide(color: c.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => showSkPopover(
              context,
              width: 264,
              child: _StylePopover(controller: controller),
            ),
            child: SizedBox(
              width: 112,
              height: height,
              child: Row(
                children: [
                  const SizedBox(width: 8),
                  Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(color: c.line),
                    ),
                  ),
                  const SizedBox(width: 6),
                  DashSample(
                    dash: style.dash ?? LineDash.solid,
                    color: color,
                    strokeWidth: style.width ?? 1.6,
                    length: 24,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      style.widthText(Localizations.localeOf(context).toLanguageTag()),
                      maxLines: 1,
                      style: SkText.body,
                    ),
                  ),
                  SkIconView(SkIcon.chevronDown, size: 16, color: c.stroke),
                  const SizedBox(width: 4),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StylePopover extends StatelessWidget {
  const _StylePopover({required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final style = _CurrentStyle(controller);
        return SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: _Spaced([
            Text(styleTitle(l, controller), style: SkText.strong),
            Align(
              alignment: Alignment.centerLeft,
              child: StyleColorDots(controller: controller),
            ),
            StyleWidthField(controller: controller, label: l.lineWidth),
            if (style.canDash)
              Column(
                children: [
                  for (final dash in LineDash.values)
                    Semantics(
                      button: true,
                      selected: style.dash == dash,
                      child: Material(
                        color: style.dash == dash ? c.accentTint : Colors.transparent,
                        borderRadius: BorderRadius.circular(controlRadius),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => controller.setStyle(dash: dash),
                          child: SizedBox(
                            height: UiMetrics.of(context).menuItem,
                            child: Row(
                              children: [
                                const SizedBox(width: 8),
                                DashSample(dash: dash, color: c.stroke),
                                const SizedBox(width: 12),
                                Text(dashLabel(l, dash)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
          ]),
        );
      },
    );
  }
}

/// Amostra de um traço, desenhada como no desenho.
class DashSample extends StatelessWidget {
  const DashSample({
    super.key,
    required this.dash,
    required this.color,
    this.strokeWidth = 1.6,
    this.length = 34,
  });

  final LineDash dash;
  final Color color;
  final double strokeWidth;
  final double length;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size(length, 8),
        painter: _DashPainter(dash, color, strokeWidth.clamp(0.5, 6).toDouble()),
      );
}

class _DashPainter extends CustomPainter {
  const _DashPainter(this.dash, this.color, this.strokeWidth);

  final LineDash dash;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final line = LineShape(id: '', layer: 0, a: Vec2(0, y), b: Vec2(size.width, y));
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = strokeWidth
      ..color = color;
    drawShape(canvas, line, (p) => Offset(p.x, p.y), 1, paint, dash);
  }

  @override
  bool shouldRepaint(_DashPainter old) =>
      old.dash != dash || old.color != color || old.strokeWidth != strokeWidth;
}

// --------------------------------------------------------- painel do computador

/// Seção do painel com título que abre e fecha.
class PanelSection extends StatefulWidget {
  const PanelSection({
    super.key,
    required this.title,
    required this.child,
    this.actions = const [],
    this.padding = const EdgeInsets.fromLTRB(12, 0, 12, 12),
  });

  final String title;
  final Widget child;
  final List<Widget> actions;
  final EdgeInsets padding;

  @override
  State<PanelSection> createState() => _PanelSectionState();
}

class _PanelSectionState extends State<PanelSection> {
  bool _open = true;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 32,
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  expanded: _open,
                  child: InkWell(
                    onTap: () => setState(() => _open = !_open),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Row(
                        children: [
                          SkIconView(_open ? SkIcon.chevronDown : SkIcon.chevronRight, size: 16),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              widget.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: SkText.strong,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              ...widget.actions,
              if (widget.actions.isNotEmpty) const SizedBox(width: 4),
            ],
          ),
        ),
        if (_open) Padding(padding: widget.padding, child: widget.child),
      ],
    );
  }
}

/// Rótulo à esquerda e controle à direita.
class _LabeledRow extends StatelessWidget {
  const _LabeledRow({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 24),
        child: Row(
          children: [
            SizedBox(
              width: 80,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SkText.label.copyWith(color: CadColors.of(context).muted),
              ),
            ),
            Expanded(child: child),
          ],
        ),
      );
}

/// Painel fixo à direita no computador: o objeto selecionado ou, sem seleção,
/// as opções do desenho.
class PropertiesPanel extends StatelessWidget {
  const PropertiesPanel({super.key, required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Material(
        color: c.panel,
        child: ListView(
          children: [
            Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              alignment: Alignment.centerLeft,
              child: Text(
                propertiesTitle(l, controller),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SkText.tab,
              ),
            ),
            const Divider(),
            ..._sections(context, l),
          ],
        ),
      ),
    );
  }

  List<Widget> _sections(BuildContext context, AppLocalizations l) {
    final shape = controller.selected;
    final style = _CurrentStyle(controller);
    if (style.forNext) {
      return [
        PanelSection(
          key: const ValueKey('unit'),
          title: l.sectionUnitGrid,
          child: _Spaced([
            _LabeledRow(label: l.unitLabel, child: UnitSelect(controller: controller)),
            _LabeledRow(label: l.snapGrid, child: _GridSelect(controller: controller)),
          ]),
        ),
        const Divider(),
        PanelSection(
          key: const ValueKey('snap'),
          title: l.shortcutGroupSnap,
          child: _LabeledRow(
            label: l.offsetDistance,
            child: _SnapRadiusField(controller: controller),
          ),
        ),
        const Divider(),
      ];
    }
    final color = style.customColor;
    return [
      PanelSection(
        key: const ValueKey('object'),
        title: l.sectionObject,
        child: _Spaced([
          if (shape != null)
            _LabeledRow(label: l.propKind, child: Text(shapeLabel(l, shape))),
          _LabeledRow(label: l.layer, child: LayerSelect(controller: controller)),
        ]),
      ),
      const Divider(),
      if (shape != null) ...[
        PanelSection(
          key: const ValueKey('geometry'),
          title: l.sectionGeometry(controller.document.unit.symbol),
          child: _FieldGrid(fields: geometryFields(context, controller, shape)),
        ),
        const Divider(),
      ],
      PanelSection(
        key: const ValueKey('style'),
        title: l.style,
        child: _Spaced([
          _LabeledRow(
            label: l.lineColor,
            child: Align(
              alignment: Alignment.centerLeft,
              child: StyleColorDots(controller: controller),
            ),
          ),
          _LabeledRow(
            label: l.currentColor,
            child: Text(
              style.mixedColor
                  ? l.mixedValues
                  : color == null
                      ? l.colorAutomatic
                      : colorToHex(color),
            ),
          ),
          _LabeledRow(
            label: l.lineWidth,
            child: Row(
              children: [
                Expanded(child: StyleWidthField(controller: controller)),
                if (!style.autoWidth)
                  SkIconButton(
                    icon: SkIcon.reset,
                    tooltip: l.widthReset,
                    size: 28,
                    iconSize: 18,
                    onPressed: () => controller.setStyle(resetWidth: true),
                  ),
              ],
            ),
          ),
          _LabeledRow(label: l.lineStyle, child: StyleDashSelect(controller: controller)),
        ]),
      ),
      const Divider(),
    ];
  }
}

/// Título das propriedades: o que está selecionado ou o próprio desenho.
String propertiesTitle(AppLocalizations l, EditorController c) =>
    c.selectionCount == 0 ? l.drawingProperties : selectionTitle(l, c);

/// Nome do que está selecionado: o tipo do objeto ou quantos são.
String selectionTitle(AppLocalizations l, EditorController c) {
  final shape = c.selected;
  return shape == null ? l.multiSelected(c.selectionCount) : shapeLabel(l, shape);
}

/// Unidade do desenho.
class UnitSelect extends StatelessWidget {
  const UnitSelect({super.key, required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) => SkSelect<LengthUnit>(
        value: controller.document.unit,
        options: {for (final u in LengthUnit.values) u: u.symbol},
        onChanged: controller.setUnit,
      );
}

class _GridSelect extends StatelessWidget {
  const _GridSelect({required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) => SkSelect<double>(
        value: controller.customGridMm ?? 0,
        options: gridStepOptions(context, controller),
        onChanged: (v) => controller.setGridStep(v == 0 ? null : v),
      );
}

class _SnapRadiusField extends StatelessWidget {
  const _SnapRadiusField({required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) => NumField(
        text: '${controller.snapRadiusPx.round()}',
        suffix: 'px',
        onCommit: (text) {
          final v = LengthUnit.parseNumber(text);
          if (v == null || v <= 0) return false;
          controller.setSnapRadius(v.clamp(4, 60).roundToDouble());
          return true;
        },
      );
}

// ------------------------------------------------------------ painel de toque

/// Propriedades no tablet e no celular: painel ao lado ou folha embaixo.
/// Com [twoColumns], a geometria fica à esquerda e o estilo à direita.
class PropertiesSheet extends StatelessWidget {
  const PropertiesSheet({
    super.key,
    required this.controller,
    required this.onClose,
    this.twoColumns = false,
  });

  final EditorController controller;
  final VoidCallback onClose;
  final bool twoColumns;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final hasSelection = controller.selectionCount > 0;
        final shape = controller.selected;

        Widget labeled(String label, Widget child) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [SkLabel(label), child],
            );

        final List<Widget> first;
        final List<Widget> second;
        final layer = labeled(l.layer, LayerSelect(controller: controller));
        final geometry = shape == null
            ? null
            : labeled(
                l.sectionGeometry(controller.document.unit.symbol),
                _FieldGrid(fields: geometryFields(context, controller, shape)),
              );
        if (hasSelection) {
          final style = [
            labeled(
              l.lineColor,
              Align(
                alignment: Alignment.centerLeft,
                child: StyleColorDots(controller: controller),
              ),
            ),
            Row(
              children: [
                Expanded(child: StyleWidthField(controller: controller, label: l.lineWidth)),
                const SizedBox(width: 8),
                Expanded(child: StyleDashSelect(controller: controller)),
              ],
            ),
          ];
          first = twoColumns ? [if (geometry != null) geometry] : [layer];
          second = twoColumns ? [layer, ...style] : [if (geometry != null) geometry, ...style];
        } else {
          first = [
            labeled(l.unitLabel, UnitSelect(controller: controller)),
            labeled(l.gridSpacing, _GridSelect(controller: controller)),
          ];
          second = [labeled(l.snapDistance, _SnapRadiusField(controller: controller))];
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PanelTitle(title: propertiesTitle(l, controller), onClose: onClose),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: twoColumns && first.isNotEmpty
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: _Spaced(first)),
                          const SizedBox(width: 24),
                          Expanded(child: _Spaced(second)),
                        ],
                      )
                    : _Spaced([...first, ...second]),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Título de um painel de toque, com o X para fechar.
class PanelTitle extends StatelessWidget {
  const PanelTitle({super.key, required this.title, required this.onClose});

  final String title;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SkText.title,
              ),
            ),
            SkIconButton(
              icon: SkIcon.close,
              tooltip: AppLocalizations.of(context)!.close,
              onPressed: onClose,
            ),
          ],
        ),
      );
}
