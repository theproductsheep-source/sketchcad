import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/commands.dart';
import '../core/geometry.dart';
import '../core/perspective.dart';
import '../core/theme.dart';
import '../l10n/app_localizations.dart';
import '../ui/labels.dart';
import 'editor_controller.dart';

final List<String> _commandHistory = [];

/// Camadas flutuantes sobre o canvas: dica da ferramenta (em cima) e barra de
/// comandos (embaixo). Só ocupam o espaço dos próprios widgets.
class CanvasOverlays extends StatelessWidget {
  const CanvasOverlays({
    super.key,
    required this.controller,
    this.topInset = 8,
    this.bottomInset = 10,
  });

  final EditorController controller;
  final double topInset;
  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned(
          top: topInset,
          left: 12,
          right: 12,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: ToolHintBar(controller: controller),
            ),
          ),
        ),
        Positioned(
          left: 12,
          right: 12,
          bottom: bottomInset,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: CommandBar(controller: controller),
            ),
          ),
        ),
      ],
    );
  }
}

/// Dica do que fazer agora com a ferramenta ativa, avisos e os controles da
/// ferramenta (modo do arco, concluir polilinha, distância do offset, tipo de cota).
class ToolHintBar extends StatelessWidget {
  const ToolHintBar({super.key, required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final tool = controller.tool;
        final notice = controller.notice;
        final shownNotice = notice != null && notice != Notice.unknownCommand ? notice : null;
        final hasControls = tool.isClickTool || tool == Tool.brush || tool == Tool.perspective;
        if (!hasControls && shownNotice == null) return const SizedBox.shrink();

        String? warning;
        if (shownNotice != null) {
          warning = noticeText(l, shownNotice, controller.noticeArg);
        } else if (tool == Tool.offset &&
            controller.pickedShape != null &&
            controller.offsetError != null) {
          warning = offsetErrorText(l, controller.offsetError!);
        }

        final controls = <Widget>[];
        switch (tool) {
          case Tool.arc:
            controls
              ..add(ChoiceChip(
                label: Text(l.arcMode3pt),
                selected: !controller.arcByCenter,
                onSelected: (_) => controller.setArcByCenter(false),
              ))
              ..add(ChoiceChip(
                label: Text(l.arcModeCenter),
                selected: controller.arcByCenter,
                onSelected: (_) => controller.setArcByCenter(true),
              ));
          case Tool.polyline:
            controls
              ..add(FilledButton.tonal(
                onPressed: controller.canFinishPolyline ? controller.finishPolyline : null,
                child: Text(l.polyFinish),
              ))
              ..add(OutlinedButton(
                onPressed: controller.canClosePolyline
                    ? () => controller.finishPolyline(closed: true)
                    : null,
                child: Text(l.polyClose),
              ));
          case Tool.brush:
            controls
              ..add(_LabeledSlider(
                label: l.brushThickness,
                value: controller.brushWidthPx,
                min: 0.5,
                max: 12,
                text: controller.brushWidthPx.toStringAsFixed(1),
                onChanged: controller.setBrushWidth,
              ))
              ..add(Text(l.brushSmoothing, style: const TextStyle(fontSize: 12)))
              ..addAll([
                for (var i = 0; i < 4; i++)
                  ChoiceChip(
                    label: Text([
                      l.brushSmoothNone,
                      l.brushSmoothLow,
                      l.brushSmoothMid,
                      l.brushSmoothHigh,
                    ][i]),
                    selected: controller.brushSmoothing == i,
                    onSelected: (_) => controller.setBrushSmoothing(i),
                  ),
              ])
              ..add(FilterChip(
                label: Text(l.brushPressure),
                selected: controller.brushPressure,
                onSelected: (_) => controller.toggleBrushPressure(),
              ));
          case Tool.perspective:
            final grid = controller.perspective;
            if (grid != null) {
              final two = grid.isTwoPoint;
              controls
                ..add(ChoiceChip(
                  label: Text(l.perspMode1),
                  selected: !two,
                  onSelected: (_) => controller.setPerspectiveMode(PerspectiveMode.onePoint),
                ))
                ..add(ChoiceChip(
                  label: Text(l.perspMode2),
                  selected: two,
                  onSelected: (_) => controller.setPerspectiveMode(PerspectiveMode.twoPoint),
                ))
                ..add(_LabeledSlider(
                  label: l.perspDensity,
                  value: grid.density.toDouble(),
                  min: PerspectiveGrid.minDensity.toDouble(),
                  max: PerspectiveGrid.maxDensity.toDouble(),
                  divisions: PerspectiveGrid.maxDensity - PerspectiveGrid.minDensity,
                  text: '${grid.density}',
                  onChanged: (v) => controller.updatePerspective(grid.copyWith(density: v.round())),
                ))
                ..add(FilterChip(
                  label: Text(two ? l.perspLeft : l.perspFront),
                  selected: grid.showLeft,
                  onSelected: (v) => controller.updatePerspective(grid.copyWith(showLeft: v)),
                ))
                ..add(FilterChip(
                  label: Text(two ? l.perspRight : l.perspDepth),
                  selected: grid.showRight,
                  onSelected: (v) => controller.updatePerspective(grid.copyWith(showRight: v)),
                ))
                ..add(FilterChip(
                  label: Text(two ? l.perspFloor : l.perspRings),
                  selected: grid.showFloor,
                  onSelected: (v) => controller.updatePerspective(grid.copyWith(showFloor: v)),
                ))
                ..add(FilterChip(
                  label: Text(l.perspHorizon),
                  selected: grid.showHorizon,
                  onSelected: (v) => controller.updatePerspective(grid.copyWith(showHorizon: v)),
                ))
                ..add(FilterChip(
                  label: Text(l.perspSnap),
                  selected: controller.snapPerspective,
                  onSelected: (_) => controller.toggleSnapPerspective(),
                ))
                ..add(FilterChip(
                  label: Text(l.perspLock),
                  selected: grid.lockDirections,
                  onSelected: (v) =>
                      controller.updatePerspective(grid.copyWith(lockDirections: v)),
                ))
                ..add(OutlinedButton(
                  onPressed: controller.hidePerspective,
                  child: Text(l.perspHide),
                ));
            }
          case Tool.offset:
            controls.add(_DistanceField(controller: controller));
          case Tool.dim:
            for (final kind in DimKind.values) {
              controls.add(ChoiceChip(
                label: Text(dimKindLabel(l, kind)),
                selected: controller.dimKind == kind,
                onSelected: (_) => controller.setDimKind(kind),
              ));
            }
          default:
            break;
        }

        return Material(
          color: c.panel,
          elevation: 2,
          shadowColor: Colors.black26,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (tool == Tool.brush || tool == Tool.perspective)
                  Text(
                    tool == Tool.brush ? l.brushHint : l.perspHint,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
                  ),
                if (tool.isClickTool)
                  Text(
                    hintText(l, controller.hint),
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
                  ),
                if (warning != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.warning_amber_rounded, size: 16, color: Color(0xFFB26A00)),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            warning,
                            style: const TextStyle(fontSize: 12, color: Color(0xFFB26A00)),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (controls.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: controls,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Controle deslizante com rótulo e valor, para a barra de dicas.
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
        Text(label, style: const TextStyle(fontSize: 12)),
        SizedBox(
          width: 130,
          child: Slider(
            value: value.clamp(min, max).toDouble(),
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
          ),
        ),
        SizedBox(width: 28, child: Text(text, style: const TextStyle(fontSize: 12))),
      ],
    );
  }
}

String _trimNumber(String text) {
  if (!text.contains(RegExp(r'[.,]'))) return text;
  return text.replaceFirst(RegExp(r'[.,]?0+$'), '');
}

/// Campo da distância do offset, na unidade do desenho.
class _DistanceField extends StatefulWidget {
  const _DistanceField({required this.controller});

  final EditorController controller;

  @override
  State<_DistanceField> createState() => _DistanceFieldState();
}

class _DistanceFieldState extends State<_DistanceField> {
  final TextEditingController _text = TextEditingController();
  final FocusNode _focus = FocusNode();
  bool _initialized = false;

  EditorController get _c => widget.controller;

  String get _locale => Localizations.localeOf(context).toLanguageTag();

  String _format() => _trimNumber(_c.document.unit.formatPlain(_c.offsetDistanceMm, _locale));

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
    return SizedBox(
      width: 190,
      child: TextField(
        controller: _text,
        focusNode: _focus,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: const TextStyle(fontSize: 13),
        decoration: InputDecoration(
          isDense: true,
          labelText: l.offsetDistance,
          suffixText: unit.symbol,
          border: const OutlineInputBorder(),
        ),
        onChanged: (value) {
          final mm = unit.parse(value, _locale);
          if (mm != null && mm > 0) _c.setOffsetDistance(mm);
        },
        onSubmitted: (_) => _focus.unfocus(),
        onTapOutside: (_) => _focus.unfocus(),
      ),
    );
  }
}

/// Barra de comandos: abre com Enter, completa com Tab e executa com Enter.
class CommandBar extends StatelessWidget {
  const CommandBar({super.key, required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => controller.commandBarOpen
          ? _CommandPanel(controller: controller)
          : const SizedBox.shrink(),
    );
  }
}

class _CommandPanel extends StatefulWidget {
  const _CommandPanel({required this.controller});

  final EditorController controller;

  @override
  State<_CommandPanel> createState() => _CommandPanelState();
}

class _CommandPanelState extends State<_CommandPanel> {
  final TextEditingController _text = TextEditingController();
  final FocusNode _focus = FocusNode();
  int _historyPos = -1;

  EditorController get _c => widget.controller;

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _setText(String value) {
    _text.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    setState(() {});
  }

  void _run() {
    final value = _text.text;
    final result = _c.runCommand(value);
    if (result == CommandResult.unknown) {
      _text.selection = TextSelection(baseOffset: 0, extentOffset: _text.text.length);
      setState(() {});
      return;
    }
    if (result == CommandResult.ok) {
      _commandHistory.remove(value.trim());
      _commandHistory.add(value.trim());
      if (_commandHistory.length > 50) _commandHistory.removeAt(0);
    }
    _c.closeCommandBar();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _c.closeCommandBar();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.tab) {
      final matches = suggestCommands(_text.text);
      if (matches.isNotEmpty) _setText('${matches.first.name} ');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp && _commandHistory.isNotEmpty) {
      _historyPos = (_historyPos + 1).clamp(0, _commandHistory.length - 1);
      _setText(_commandHistory[_commandHistory.length - 1 - _historyPos]);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      if (_historyPos > 0) {
        _historyPos -= 1;
        _setText(_commandHistory[_commandHistory.length - 1 - _historyPos]);
      } else {
        _historyPos = -1;
        _setText('');
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    final suggestions = suggestCommands(_text.text, limit: 5);
    final unknown = _c.notice == Notice.unknownCommand
        ? noticeText(l, Notice.unknownCommand, _c.noticeArg)
        : null;

    return Material(
      color: c.panel,
      elevation: 4,
      shadowColor: Colors.black38,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final def in suggestions)
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () {
                  _setText('${def.name} ');
                  _focus.requestFocus();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 108,
                        child: Text(
                          def.name,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 13,
                            color: c.accent,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          commandDescription(l, def.id),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: c.muted),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (suggestions.isNotEmpty) const Divider(height: 10),
            Focus(
              onKeyEvent: _onKey,
              child: TextField(
                controller: _text,
                focusNode: _focus,
                autofocus: true,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.go,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 14),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  prefixIcon: Icon(Icons.chevron_right, color: c.accent),
                  prefixIconConstraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                  hintText: l.commandBarPlaceholder,
                  hintStyle: TextStyle(fontSize: 13, color: c.muted),
                ),
                onChanged: (_) {
                  _historyPos = -1;
                  if (_c.notice == Notice.unknownCommand) _c.notice = null;
                  setState(() {});
                },
                onSubmitted: (_) => _run(),
              ),
            ),
            if (unknown != null)
              Padding(
                padding: const EdgeInsets.only(left: 4, top: 2),
                child: Text(unknown, style: const TextStyle(fontSize: 12, color: Color(0xFFB3261E))),
              )
            else
              Padding(
                padding: const EdgeInsets.only(left: 4, top: 2),
                child: Text(l.commandBarKeys, style: TextStyle(fontSize: 11, color: c.muted)),
              ),
          ],
        ),
      ),
    );
  }
}
