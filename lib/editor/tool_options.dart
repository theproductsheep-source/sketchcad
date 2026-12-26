import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../core/geometry.dart';
import '../core/perspective.dart';
import '../core/shortcuts.dart';
import '../core/theme.dart';
import '../core/units.dart';
import '../l10n/app_localizations.dart';
import '../ui/adaptive.dart';
import '../ui/controls.dart';
import '../ui/labels.dart';
import '../ui/sk_icons.dart';
import 'editor_controller.dart';
import 'properties.dart';
import 'tool_actions.dart';

/// O que fazer agora com a ferramenta ativa.
String? toolHint(AppLocalizations l, EditorController c) => switch (c.tool) {
      Tool.brush => l.brushHint,
      Tool.perspective => l.perspHint,
      final tool when tool.isTransform && c.pendingTransformValue != null && !c.transformPicking =>
        l.hintPendingValue(c.pendingTransformValue!),
      final tool when tool.isClickTool => hintText(l, c.hint),
      _ => null,
    };

/// Aviso para mostrar sobre o desenho, se houver um.
String? _toolWarning(AppLocalizations l, EditorController c) {
  final notice = c.notice;
  // O comando desconhecido aparece na própria linha de comando.
  if (notice != null && notice != Notice.unknownCommand) {
    return noticeText(l, notice, c.noticeArg);
  }
  final error = c.offsetError;
  if (c.tool == Tool.offset && c.pickedShape != null && error != null) {
    return offsetErrorText(l, error);
  }
  return null;
}

List<String> _smoothingLabels(AppLocalizations l) => [
      l.brushSmoothNone,
      l.brushSmoothLow,
      l.brushSmoothMid,
      l.brushSmoothHigh,
    ];

Widget _polylineFinish(AppLocalizations l, EditorController c) => FilledButton(
      onPressed: c.canFinishPolyline ? c.finishPolyline : null,
      child: Text(l.polyFinish),
    );

Widget _polylineClose(AppLocalizations l, EditorController c) => OutlinedButton(
      onPressed: c.canClosePolyline ? () => c.finishPolyline(closed: true) : null,
      child: Text(l.polyClose),
    );

/// Na fase de seleção da modificação: segue para o ponto base (o Enter faz o
/// mesmo no teclado).
Widget _transformPickDone(AppLocalizations l, EditorController c) => FilledButton(
      onPressed: c.selectionCount > 0 ? c.confirmTransformPick : null,
      child: Text(l.polyFinish),
    );

Widget _brushWidth(AppLocalizations l, EditorController c) => _LabeledSlider(
      label: l.brushThickness,
      value: c.brushWidthPx,
      min: 0.5,
      max: 12,
      text: NumberFormat('0.0', l.localeName).format(c.brushWidthPx),
      onChanged: c.setBrushWidth,
    );

Widget _perspectiveDensity(AppLocalizations l, EditorController c, PerspectiveGrid grid) =>
    _LabeledSlider(
      label: l.perspDensity,
      value: grid.density.toDouble(),
      min: PerspectiveGrid.minDensity.toDouble(),
      max: PerspectiveGrid.maxDensity.toDouble(),
      divisions: PerspectiveGrid.maxDensity - PerspectiveGrid.minDensity,
      text: '${grid.density}',
      onChanged: (v) => c.updatePerspective(grid.copyWith(density: v.round())),
    );

/// O que se liga e desliga na grade de perspectiva: rótulo, estado e troca.
List<(String, bool, VoidCallback)> _perspectiveSwitches(
  AppLocalizations l,
  EditorController c,
  PerspectiveGrid grid,
) {
  final two = grid.isTwoPoint;
  VoidCallback set(PerspectiveGrid next) => () => c.updatePerspective(next);
  return [
    (two ? l.perspLeft : l.perspFront, grid.showLeft, set(grid.copyWith(showLeft: !grid.showLeft))),
    (
      two ? l.perspRight : l.perspDepth,
      grid.showRight,
      set(grid.copyWith(showRight: !grid.showRight)),
    ),
    (
      two ? l.perspFloor : l.perspRings,
      grid.showFloor,
      set(grid.copyWith(showFloor: !grid.showFloor)),
    ),
    (l.perspHorizon, grid.showHorizon, set(grid.copyWith(showHorizon: !grid.showHorizon))),
    (l.perspSnap, c.snapPerspective, c.toggleSnapPerspective),
    (
      l.perspLock,
      grid.lockDirections,
      set(grid.copyWith(lockDirections: !grid.lockDirections)),
    ),
  ];
}

/// Opções da ferramenta ativa para a faixa do computador e do tablet, em
/// formato compacto; com [narrow], mais ainda, e o que não cabe vai para um
/// botão de ajustes. A espessura do pincel fica no Estilo. Vazia quando a ferramenta não tem opções ou quando a aba
/// [tab] já as mostra.
List<Widget> ribbonToolOptions(
  BuildContext context,
  EditorController c,
  EditorTab tab, {
  bool narrow = false,
}) {
  final l = AppLocalizations.of(context)!;

  Widget choice(
    SkIcon icon,
    String label,
    bool selected,
    VoidCallback onTap, {
    AppAction? shortcut,
  }) =>
      _ActionButton(
        ToolAction(
          icon: icon,
          label: label,
          selected: selected,
          onTap: onTap,
          shortcut: shortcut,
        ),
      );

  Widget adjust(List<SkMenuItem<VoidCallback>> menu) =>
      _ActionButton(ToolAction(icon: SkIcon.snapOptions, label: l.moreOptions, menu: menu));

  switch (c.tool) {
    case Tool.arc:
      return [
        choice(SkIcon.arc3p, l.arcMode3pt, !c.arcByCenter, () => c.setArcByCenter(false)),
        choice(SkIcon.arcCenter, l.arcModeCenter, c.arcByCenter, () => c.setArcByCenter(true)),
      ];
    case Tool.polyline:
      return [_polylineFinish(l, c), _polylineClose(l, c)];
    case Tool.brush:
      return [
        SizedBox(
          width: narrow ? 100 : 150,
          child: SkSelect<int>(
            tooltip: l.brushSmoothing,
            label: narrow ? null : l.brushSmoothing,
            value: c.brushSmoothing,
            options: _smoothingLabels(l).asMap(),
            onChanged: c.setBrushSmoothing,
          ),
        ),
        if (narrow)
          adjust([SkMenuItem(c.toggleBrushPressure, l.brushPressure, checked: c.brushPressure)])
        else
          Tooltip(
            message: l.brushPressure,
            child: SkToggle(
              label: l.brushPressureShort,
              selected: c.brushPressure,
              outlined: true,
              onTap: c.toggleBrushPressure,
            ),
          ),
      ];
    case Tool.perspective:
      final grid = c.perspective;
      if (grid == null) return const [];
      return [
        choice(SkIcon.persp1, l.perspMode1, !grid.isTwoPoint,
            () => c.setPerspectiveMode(PerspectiveMode.onePoint)),
        choice(SkIcon.persp2, l.perspMode2, grid.isTwoPoint,
            () => c.setPerspectiveMode(PerspectiveMode.twoPoint)),
        if (!narrow)
          SizedBox(
            width: 100,
            child: NumField(
              label: l.perspDensity,
              text: '${grid.density}',
              onCommit: (text) {
                final v = LengthUnit.parseNumber(text);
                if (v == null || v <= 0) return false;
                c.updatePerspective(grid.copyWith(density: v.round()));
                return true;
              },
            ),
          ),
        adjust([
          if (narrow)
            for (final n in {4, 8, 12, 16, 24, grid.density}.toList()..sort())
              SkMenuItem(
                () => c.updatePerspective(grid.copyWith(density: n)),
                '${l.perspDensity}: $n',
                checked: grid.density == n,
              ),
          for (final (label, on, toggle) in _perspectiveSwitches(l, c, grid))
            SkMenuItem(toggle, label, checked: on),
          SkMenuItem(c.hidePerspective, l.perspHide),
        ]),
      ];
    case Tool.offset:
      return [_DistanceField(controller: c, labelInside: true)];
    case Tool.dim:
      // A aba Anotar já tem os tipos de cota.
      if (tab == EditorTab.annotate) return const [];
      if (narrow) {
        return [
          SizedBox(
            width: 130,
            child: SkSelect<DimKind>(
              tooltip: l.toolDimension,
              value: c.dimKind,
              options: {for (final kind in DimKind.values) kind: dimKindLabel(l, kind)},
              onChanged: c.setDimKind,
            ),
          ),
        ];
      }
      return [
        for (final kind in DimKind.values)
          choice(dimKindIcon(kind), dimKindLabel(l, kind), c.dimKind == kind,
              () => c.setDimKind(kind),
              shortcut: dimShortcut(kind)),
      ];
    case Tool.move || Tool.copy || Tool.rotate || Tool.mirror || Tool.scale:
      return [
        if (c.transformPicking) _transformPickDone(l, c),
        if (c.tool != Tool.copy)
          // Ao lado do Concluir, na faixa estreita, só cabe o ícone.
          if (narrow && c.transformPicking)
            choice(SkIcon.keepOriginal, l.keepOriginal, c.keepOriginal, c.toggleKeepOriginal)
          else
            SkToggle(
              label: l.keepOriginal,
              selected: c.keepOriginal,
              outlined: true,
              onTap: c.toggleKeepOriginal,
            ),
      ];
    case Tool.select || Tool.line || Tool.rect || Tool.circle || Tool.pan || Tool.paste:
      return const [];
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton(this.action);

  final ToolAction action;

  @override
  Widget build(BuildContext context) => SkIconButton(
        icon: action.icon,
        tooltip: action.label,
        action: action.shortcut,
        size: UiMetrics.of(context).toolButton,
        selected: action.selected,
        chevron: action.menu != null,
        onPressed: () => action.run(context),
      );
}

/// As mesmas opções para o cartão do celular, com texto em tudo.
List<Widget> _phoneToolOptions(AppLocalizations l, EditorController c) {
  Widget toggle(String label, bool selected, VoidCallback onTap) =>
      SkToggle(label: label, selected: selected, outlined: true, onTap: onTap);

  switch (c.tool) {
    case Tool.arc:
      return [
        toggle(l.arcMode3pt, !c.arcByCenter, () => c.setArcByCenter(false)),
        toggle(l.arcModeCenter, c.arcByCenter, () => c.setArcByCenter(true)),
      ];
    case Tool.polyline:
      return [_polylineFinish(l, c), _polylineClose(l, c)];
    case Tool.brush:
      return [
        _brushWidth(l, c),
        Text(l.brushSmoothing),
        for (final (i, label) in _smoothingLabels(l).indexed)
          toggle(label, c.brushSmoothing == i, () => c.setBrushSmoothing(i)),
        toggle(l.brushPressure, c.brushPressure, c.toggleBrushPressure),
      ];
    case Tool.perspective:
      final grid = c.perspective;
      if (grid == null) return const [];
      return [
        toggle(l.perspMode1, !grid.isTwoPoint,
            () => c.setPerspectiveMode(PerspectiveMode.onePoint)),
        toggle(l.perspMode2, grid.isTwoPoint,
            () => c.setPerspectiveMode(PerspectiveMode.twoPoint)),
        _perspectiveDensity(l, c, grid),
        for (final (label, on, onTap) in _perspectiveSwitches(l, c, grid)) toggle(label, on, onTap),
        OutlinedButton(onPressed: c.hidePerspective, child: Text(l.perspHide)),
      ];
    case Tool.offset:
      return [_DistanceField(controller: c)];
    case Tool.dim:
      return [
        for (final kind in DimKind.values)
          toggle(dimKindLabel(l, kind), c.dimKind == kind, () => c.setDimKind(kind)),
      ];
    case Tool.move || Tool.copy || Tool.rotate || Tool.mirror || Tool.scale:
      return [
        if (c.transformPicking) _transformPickDone(l, c),
        if (c.tool != Tool.copy) toggle(l.keepOriginal, c.keepOriginal, c.toggleKeepOriginal),
      ];
    case Tool.select || Tool.line || Tool.rect || Tool.circle || Tool.pan || Tool.paste:
      return const [];
  }
}

/// Cartão sobre o desenho: os avisos em todas as telas; a dica da ferramenta
/// no toque (no computador ela fica na linha de comando); e as opções só no
/// celular (nos outros elas ficam na faixa).
class ToolHintCard extends StatelessWidget {
  const ToolHintCard({super.key, required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final format = formFactor(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final hint = format.touch ? toolHint(l, controller) : null;
        final warning = _toolWarning(l, controller);
        if (hint == null && warning == null) return const SizedBox.shrink();
        final controls = format.isPhone ? _phoneToolOptions(l, controller) : const <Widget>[];
        final error = Theme.of(context).colorScheme.error;

        final card = SkCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (hint != null) Text(hint, style: SkText.strong),
              if (warning != null)
                Padding(
                  padding: EdgeInsets.only(top: hint == null ? 0 : 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SkIconView(SkIcon.warning, size: 16, color: error),
                      const SizedBox(width: 4),
                      Flexible(child: Text(warning, style: SkText.body.copyWith(color: error))),
                    ],
                  ),
                ),
              // Uma linha só que rola, para não tapar o desenho.
              if (controls.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final (i, child) in controls.indexed) ...[
                          if (i > 0) const SizedBox(width: 8),
                          child,
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
        // Sem botões, o cartão não atrapalha quem desenha por baixo dele.
        return controls.isEmpty ? IgnorePointer(child: card) : card;
      },
    );
  }
}

/// Controle deslizante com rótulo e valor.
class _LabeledSlider extends StatelessWidget {
  const _LabeledSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.text,
    required this.onChanged,
    this.divisions,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final String text;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label),
        SizedBox(
          width: 130,
          height: UiMetrics.of(context).control,
          child: Slider(
            value: value.clamp(min, max).toDouble(),
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
          ),
        ),
        SizedBox(width: 28, child: Text(text)),
      ],
    );
  }
}

/// Campo da distância do offset, na unidade do desenho.
class _DistanceField extends StatefulWidget {
  const _DistanceField({required this.controller, this.labelInside = false});

  final EditorController controller;

  /// O nome dentro da caixa, como nos outros campos da faixa.
  final bool labelInside;

  @override
  State<_DistanceField> createState() => _DistanceFieldState();
}

class _DistanceFieldState extends State<_DistanceField> {
  final TextEditingController _text = TextEditingController();
  final FocusNode _focus = FocusNode();
  bool _initialized = false;

  EditorController get _c => widget.controller;

  String get _locale => Localizations.localeOf(context).toLanguageTag();

  String _format() =>
      LengthUnit.trimZeros(_c.document.unit.formatPlain(_c.offsetDistanceMm, _locale));

  void _sync() {
    if (!mounted || _focus.hasFocus) return;
    final text = _format();
    if (_text.text != text) _text.text = text;
  }

  @override
  void initState() {
    super.initState();
    _c.addListener(_sync);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      _text.text = _format();
    }
  }

  @override
  void dispose() {
    _c.removeListener(_sync);
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final unit = _c.document.unit;
    final inside = widget.labelInside;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!inside) ...[Text(l.offsetDistance), const SizedBox(width: 8)],
        SizedBox(
          width: inside ? 150 : 120,
          child: TextField(
            controller: _text,
            focusNode: _focus,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              suffixText: unit.symbol,
              prefixIconConstraints: const BoxConstraints(),
              prefixIcon: inside
                  ? Padding(
                      padding: const EdgeInsets.only(left: 8, right: 6),
                      child: Text(
                        l.offsetDistance,
                        style: SkText.label.copyWith(color: CadColors.of(context).muted),
                      ),
                    )
                  : null,
            ),
            onChanged: (value) {
              final mm = unit.parse(value, _locale);
              if (mm != null && mm > 0) _c.setOffsetDistance(mm);
            },
            onSubmitted: (_) => _focus.unfocus(),
            onTapOutside: (_) => _focus.unfocus(),
          ),
        ),
      ],
    );
  }
}
