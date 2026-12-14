import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../core/geometry.dart';
import '../core/theme.dart';
import '../core/units.dart';
import '../l10n/app_localizations.dart';
import '../ui/color_swatches.dart';
import '../ui/labels.dart';
import '../ui/shape_painting.dart';
import 'editor_controller.dart';
import '../ui/sk_icons.dart';

/// Propriedades e estilo dos objetos selecionados, e lista de camadas.
class SidePanel extends StatelessWidget {
  const SidePanel({super.key, required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();

    Widget heading(String text) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(text, style: TextStyle(fontSize: 12, color: c.muted)),
        );

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final doc = controller.document;
        final shapes = controller.selectedShapes;
        final single = controller.selected;

        return Material(
          color: c.panel,
          child: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              heading(l.properties),
              if (shapes.isEmpty)
                Text(l.noSelection, style: TextStyle(fontSize: 13, color: c.muted))
              else if (single == null)
                Text(
                  l.multiSelected(shapes.length),
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                )
              else ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    shapeLabel(l, single),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                  ),
                ),
                ..._geometryFields(l, locale, doc.unit, single),
              ],
              if (shapes.isNotEmpty) ...[
                const SizedBox(height: 12),
                _StyleSection(controller: controller, shapes: shapes),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: controller.deleteSelected,
                  icon: const SkIconView(SkIcon.delete, size: 18),
                  label: Text(l.deleteSelection),
                ),
              ],
              const SizedBox(height: 24),
              _LayersSection(controller: controller),
            ],
          ),
        );
      },
    );
  }

  /// Campos editáveis da geometria do objeto [shape].
  List<Widget> _geometryFields(
    AppLocalizations l,
    String locale,
    LengthUnit unit,
    Shape shape,
  ) {
    Widget length(String id, String label, double mm, Shape Function(double) rebuild) =>
        NumField(
          key: ValueKey('${shape.id}-$id'),
          label: label,
          text: unit.formatPlain(mm, locale),
          suffix: unit.symbol,
          onCommit: (text) {
            final mmValue = unit.parse(text, locale);
            if (mmValue == null) return false;
            controller.updateShape(rebuild(mmValue));
            return true;
          },
        );

    Widget angle(String id, String label, double deg, Shape Function(double) rebuild) =>
        NumField(
          key: ValueKey('${shape.id}-$id'),
          label: label,
          text: _formatAngle(deg, locale),
          suffix: '°',
          onCommit: (text) {
            final value = LengthUnit.parseNumber(text);
            if (value == null) return false;
            controller.updateShape(rebuild(value));
            return true;
          },
        );

    switch (shape) {
      case LineShape line:
        return [
          length('x1', 'X1', line.a.x, (v) => line.withPoints(Vec2(v, line.a.y), line.b)),
          length('y1', 'Y1', line.a.y, (v) => line.withPoints(Vec2(line.a.x, v), line.b)),
          length('x2', 'X2', line.b.x, (v) => line.withPoints(line.a, Vec2(v, line.b.y))),
          length('y2', 'Y2', line.b.y, (v) => line.withPoints(line.a, Vec2(line.b.x, v))),
          length('len', l.length, line.length, (v) {
            final rad = line.angleDegrees * math.pi / 180;
            final len = math.max(v, 0.0);
            return line.withPoints(
              line.a,
              Vec2(line.a.x + len * math.cos(rad), line.a.y - len * math.sin(rad)),
            );
          }),
          angle('ang', l.angle, line.angleDegrees, (deg) {
            final rad = deg * math.pi / 180;
            final len = line.length;
            return line.withPoints(
              line.a,
              Vec2(line.a.x + len * math.cos(rad), line.a.y - len * math.sin(rad)),
            );
          }),
        ];
      case RectShape rect:
        return [
          length('x', 'X', rect.origin.x, (v) => RectShape(
                id: rect.id, layer: rect.layer, style: rect.style,
                origin: Vec2(v, rect.origin.y), width: rect.width, height: rect.height)),
          length('y', 'Y', rect.origin.y, (v) => RectShape(
                id: rect.id, layer: rect.layer, style: rect.style,
                origin: Vec2(rect.origin.x, v), width: rect.width, height: rect.height)),
          length('w', l.width, rect.width, (v) => RectShape(
                id: rect.id, layer: rect.layer, style: rect.style,
                origin: rect.origin, width: math.max(v, 0.0), height: rect.height)),
          length('h', l.height, rect.height, (v) => RectShape(
                id: rect.id, layer: rect.layer, style: rect.style,
                origin: rect.origin, width: rect.width, height: math.max(v, 0.0))),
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
          length('cx', l.centerX, circle.center.x,
              (v) => copy(center: Vec2(v, circle.center.y))),
          length('cy', l.centerY, circle.center.y,
              (v) => copy(center: Vec2(circle.center.x, v))),
          length('r', l.radius, circle.radius, (v) => copy(radius: math.max(v, 0.0))),
          length('d', l.diameter, circle.radius * 2,
              (v) => copy(radius: math.max(v, 0.0) / 2)),
        ];
      case ArcShape arc:
        double deg(double rad) => normalizeAngle(rad) * 180 / math.pi;
        return [
          length('cx', l.centerX, arc.center.x,
              (v) => arc.withParams(center: Vec2(v, arc.center.y))),
          length('cy', l.centerY, arc.center.y,
              (v) => arc.withParams(center: Vec2(arc.center.x, v))),
          length('r', l.radius, arc.radius, (v) => arc.withParams(radius: math.max(v, 1e-6))),
          angle('a0', l.propStartAngle, deg(arc.start),
              (d) => arc.withParams(start: normalizeAngle(d * math.pi / 180))),
          angle('a1', l.propEndAngle, deg(arc.end),
              (d) => arc.withParams(end: normalizeAngle(d * math.pi / 180))),
          _InfoRow(label: l.propArcLength, value: unit.format(arc.length, locale)),
        ];
      case FreehandShape free:
        return [
          _InfoRow(label: l.propVertices, value: '${free.points.length}'),
          _InfoRow(label: l.propTotalLength, value: unit.format(free.length, locale)),
        ];
      case PolylineShape poly:
        return [
          _InfoRow(label: l.propVertices, value: '${poly.vertexCount}'),
          _InfoRow(label: l.propTotalLength, value: unit.format(poly.length, locale)),
          _InfoRow(label: l.propKind, value: poly.closed ? l.propClosed : l.propOpen),
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 6),
            child: OutlinedButton(
              onPressed: poly.closed || poly.vertexCount >= 3
                  ? () => controller.updateShape(poly.withPoints(poly.points, closed: !poly.closed))
                  : null,
              child: Text(poly.closed ? l.propOpenToggle : l.propCloseToggle),
            ),
          ),
        ];
      case DimensionShape dim:
        final label = dimLabeler(unit, locale);
        return [
          _InfoRow(label: l.propKind, value: dimKindLabel(l, dim.dimKind)),
          _InfoRow(label: l.propMeasured, value: label(dim.copyDim(clearText: true))),
          NumField(
            key: ValueKey('${shape.id}-txt'),
            label: l.propDimText,
            labelWidth: 120,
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
          if (dim.isLinear)
            length('off', l.propDimDistance, dim.offsetDistance, dim.withOffsetDistance),
        ];
    }
  }
}

/// Linha só de leitura (rótulo e valor) no painel de propriedades.
class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(color: c.grid, borderRadius: BorderRadius.circular(8)),
      child: Row(
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: c.muted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

String _formatAngle(double degrees, String locale) {
  final format = NumberFormat.decimalPatternDigits(locale: locale, decimalDigits: 1);
  format.turnOffGrouping();
  return format.format(degrees);
}

/// Campo numérico que aplica o valor ao sair do campo ou ao apertar Enter.
class NumField extends StatefulWidget {
  const NumField({
    super.key,
    required this.label,
    required this.text,
    required this.onCommit,
    this.suffix,
    this.numeric = true,
    this.labelWidth = 84,
  });

  final String label;

  /// Teclado numérico (padrão) ou de texto.
  final bool numeric;
  final double labelWidth;

  /// Valor atual já formatado.
  final String text;
  final String? suffix;

  /// Recebe o texto digitado; devolve falso se for inválido (o campo volta
  /// ao valor anterior).
  final bool Function(String text) onCommit;

  @override
  State<NumField> createState() => NumFieldState();
}

class NumFieldState extends State<NumField> {
  late final TextEditingController _controller = TextEditingController(text: widget.text);
  late final FocusNode _focus = FocusNode()..addListener(_onFocus);
  bool _sync = false;

  void _onFocus() {
    if (!_focus.hasFocus) _commit();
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
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(color: c.grid, borderRadius: BorderRadius.circular(8)),
      child: Row(
        children: [
          SizedBox(
            width: widget.labelWidth,
            child: Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: c.muted),
            ),
          ),
          Expanded(
            child: TextField(
              controller: _controller,
              focusNode: _focus,
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 12),
              keyboardType: widget.numeric
                  ? const TextInputType.numberWithOptions(decimal: true, signed: true)
                  : TextInputType.text,
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                suffixText: widget.suffix,
                suffixStyle: TextStyle(fontSize: 12, color: c.muted),
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
              onSubmitted: (_) => _commit(),
            ),
          ),
        ],
      ),
    );
  }
}

/// Cor, espessura e tipo de traço dos objetos selecionados.
class _StyleSection extends StatelessWidget {
  const _StyleSection({required this.controller, required this.shapes});

  final EditorController controller;
  final List<Shape> shapes;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    final doc = controller.document;

    final firstColor = shapes.first.style.color;
    final sameColor = shapes.every((s) => s.style.color == firstColor);
    final widthAuto = shapes.every((s) => s.style.width == null);
    final width = shapeWidth(doc, shapes.first).clamp(0.5, 8.0).toDouble();
    final firstDash = shapes.first.style.dash;
    final sameDash = shapes.every((s) => s.style.dash == firstDash);

    Widget label(String text) => Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 6),
          child: Text(text, style: TextStyle(fontSize: 12, color: c.muted)),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.style, style: TextStyle(fontSize: 12, color: c.muted)),
        label(l.lineColor),
        ColorSwatches(
          value: firstColor,
          mixed: !sameColor,
          autoLabel: l.colorAutoLayer,
          onChanged: (v) => controller.setStyle(color: v, resetColor: v == null),
        ),
        label(l.lineWidth),
        Row(
          children: [
            Expanded(
              child: Slider(
                min: 0.5,
                max: 8,
                divisions: 15,
                value: width,
                label: width.toStringAsFixed(1),
                onChangeStart: (_) => controller.beginEdit(),
                onChanged: (v) => controller.setStyle(width: v, record: false),
              ),
            ),
            SizedBox(
              width: 34,
              child: Text(
                widthAuto ? 'auto' : width.toStringAsFixed(1),
                textAlign: TextAlign.end,
                style: TextStyle(fontSize: 12, color: c.muted),
              ),
            ),
            IconButton(
              tooltip: l.colorAutoLayer,
              visualDensity: VisualDensity.compact,
              iconSize: 18,
              icon: const Icon(Icons.restart_alt),
              onPressed: widthAuto ? null : () => controller.setStyle(resetWidth: true),
            ),
          ],
        ),
        label(l.lineStyle),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final d in LineDash.values)
              ChoiceChip(
                label: Text(dashLabel(l, d), style: const TextStyle(fontSize: 11)),
                visualDensity: VisualDensity.compact,
                selected: sameDash && firstDash == d,
                showCheckmark: false,
                onSelected: (_) => controller.setStyle(dash: d),
              ),
          ],
        ),
      ],
    );
  }
}

/// Lista de camadas com visibilidade, cor, nome e os botões + e −.
class _LayersSection extends StatelessWidget {
  const _LayersSection({required this.controller});

  final EditorController controller;

  Future<void> _rename(BuildContext context, int index) async {
    final l = AppLocalizations.of(context)!;
    final doc = controller.document;
    final text = TextEditingController(text: layerDisplayName(l, doc, index));
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l.layerRename),
        content: TextField(
          controller: text,
          autofocus: true,
          decoration: InputDecoration(labelText: l.nameLabel),
          onSubmitted: (v) => Navigator.pop(dialogContext, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(l.cancel)),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, text.text),
            child: Text(l.save),
          ),
        ],
      ),
    );
    if (name != null) controller.renameLayer(index, name);
  }

  Future<void> _pickColor(BuildContext context, int index) async {
    final l = AppLocalizations.of(context)!;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l.layerColor),
        content: ColorSwatches(
          value: controller.document.layers[index].color,
          autoLabel: l.colorAuto,
          onChanged: (v) {
            controller.setLayerColor(index, v);
            Navigator.pop(dialogContext);
          },
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(l.cancel)),
        ],
      ),
    );
  }

  Future<void> _remove(BuildContext context) async {
    final l = AppLocalizations.of(context)!;
    final doc = controller.document;
    final index = controller.activeLayer;
    final count = doc.shapesOnLayer(index);
    if (count > 0) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(l.layerDeleteTitle),
          content: Text(l.layerDeleteBody(layerDisplayName(l, doc, index), count)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(l.delete),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    controller.removeLayer(index);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    final doc = controller.document;
    final canRemove = doc.layerCount > 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(l.layers, style: TextStyle(fontSize: 12, color: c.muted)),
            ),
            IconButton(
              tooltip: canRemove ? l.layerRemove : l.layerLastOne,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.remove),
              onPressed: canRemove ? () => _remove(context) : null,
            ),
            IconButton(
              tooltip: l.layerAdd,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.add),
              onPressed: controller.addLayer,
            ),
          ],
        ),
        for (var i = 0; i < doc.layerCount; i++)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            selected: controller.activeLayer == i,
            selectedColor: c.accent,
            leading: IconButton(
              tooltip: layerDisplayName(l, doc, i),
              icon: Icon(
                doc.layers[i].visible
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
              onPressed: () => controller.setLayerVisible(i, !doc.layers[i].visible),
            ),
            title: Text(layerDisplayName(l, doc, i), maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _pickColor(context, i),
                  child: Tooltip(
                    message: l.layerColor,
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: layerBaseColor(c, doc.layers[i]),
                        border: Border.all(color: c.line, width: 1),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: l.layerRename,
                  visualDensity: VisualDensity.compact,
                  iconSize: 16,
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _rename(context, i),
                ),
              ],
            ),
            onTap: () => controller.setActiveLayer(i),
          ),
      ],
    );
  }
}
