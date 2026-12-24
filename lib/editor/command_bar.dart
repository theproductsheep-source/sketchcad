import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../app.dart';
import '../core/commands.dart';
import '../core/geometry.dart';
import '../core/perspective.dart';
import '../core/theme.dart';
import '../core/units.dart';
import '../l10n/app_localizations.dart';
import '../ui/adaptive.dart';
import '../ui/controls.dart';
import '../ui/labels.dart';
import '../ui/sk_icons.dart';
import 'editor_controller.dart';

final List<String> _commandHistory = [];

/// Camadas flutuantes sobre o canvas: as opções da ferramenta (em cima) e, no
/// toque, a barra de comandos (embaixo). Só ocupam o espaço dos próprios
/// widgets.
class CanvasOverlays extends StatelessWidget {
  const CanvasOverlays({super.key, required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    Widget slot(Alignment alignment, Widget child) => Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Align(
              alignment: alignment,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: child,
              ),
            ),
          ),
        );
    return Stack(
      children: [
        slot(Alignment.topCenter, ToolOptionsBar(controller: controller)),
        if (formFactor(context).touch)
          slot(
            Alignment.bottomCenter,
            ListenableBuilder(
              listenable: controller,
              builder: (context, _) => controller.commandBarOpen
                  ? CommandLine(controller: controller, floating: true)
                  : const SizedBox.shrink(),
            ),
          ),
      ],
    );
  }
}

/// O que fazer agora com a ferramenta ativa, os avisos e as opções dela (modo
/// do arco, concluir polilinha, distância do offset, tipo de cota…).
class ToolOptionsBar extends StatelessWidget {
  const ToolOptionsBar({super.key, required this.controller});

  final EditorController controller;

  Widget _toggle(String label, bool selected, VoidCallback onTap) =>
      SkToggle(label: label, selected: selected, outlined: true, onTap: onTap);

  List<Widget> _controls(AppLocalizations l) {
    final c = controller;
    switch (c.tool) {
      case Tool.arc:
        return [
          _toggle(l.arcMode3pt, !c.arcByCenter, () => c.setArcByCenter(false)),
          _toggle(l.arcModeCenter, c.arcByCenter, () => c.setArcByCenter(true)),
        ];
      case Tool.polyline:
        return [
          FilledButton(
            onPressed: c.canFinishPolyline ? c.finishPolyline : null,
            child: Text(l.polyFinish),
          ),
          OutlinedButton(
            onPressed: c.canClosePolyline ? () => c.finishPolyline(closed: true) : null,
            child: Text(l.polyClose),
          ),
        ];
      case Tool.brush:
        final smoothing = [
          l.brushSmoothNone,
          l.brushSmoothLow,
          l.brushSmoothMid,
          l.brushSmoothHigh,
        ];
        return [
          _LabeledSlider(
            label: l.brushThickness,
            value: c.brushWidthPx,
            min: 0.5,
            max: 12,
            text: NumberFormat('0.0', l.localeName).format(c.brushWidthPx),
            onChanged: c.setBrushWidth,
          ),
          Text(l.brushSmoothing),
          for (final (i, label) in smoothing.indexed)
            _toggle(label, c.brushSmoothing == i, () => c.setBrushSmoothing(i)),
          _toggle(l.brushPressure, c.brushPressure, c.toggleBrushPressure),
        ];
      case Tool.perspective:
        final grid = c.perspective;
        if (grid == null) return const [];
        final two = grid.isTwoPoint;
        void update(PerspectiveGrid next) => c.updatePerspective(next);
        return [
          _toggle(l.perspMode1, !two, () => c.setPerspectiveMode(PerspectiveMode.onePoint)),
          _toggle(l.perspMode2, two, () => c.setPerspectiveMode(PerspectiveMode.twoPoint)),
          _LabeledSlider(
            label: l.perspDensity,
            value: grid.density.toDouble(),
            min: PerspectiveGrid.minDensity.toDouble(),
            max: PerspectiveGrid.maxDensity.toDouble(),
            divisions: PerspectiveGrid.maxDensity - PerspectiveGrid.minDensity,
            text: '${grid.density}',
            onChanged: (v) => update(grid.copyWith(density: v.round())),
          ),
          _toggle(two ? l.perspLeft : l.perspFront, grid.showLeft,
              () => update(grid.copyWith(showLeft: !grid.showLeft))),
          _toggle(two ? l.perspRight : l.perspDepth, grid.showRight,
              () => update(grid.copyWith(showRight: !grid.showRight))),
          _toggle(two ? l.perspFloor : l.perspRings, grid.showFloor,
              () => update(grid.copyWith(showFloor: !grid.showFloor))),
          _toggle(l.perspHorizon, grid.showHorizon,
              () => update(grid.copyWith(showHorizon: !grid.showHorizon))),
          _toggle(l.perspSnap, c.snapPerspective, c.toggleSnapPerspective),
          _toggle(l.perspLock, grid.lockDirections,
              () => update(grid.copyWith(lockDirections: !grid.lockDirections))),
          OutlinedButton(onPressed: c.hidePerspective, child: Text(l.perspHide)),
        ];
      case Tool.offset:
        return [_DistanceField(controller: c)];
      case Tool.dim:
        return [
          for (final kind in DimKind.values)
            _toggle(dimKindLabel(l, kind), c.dimKind == kind, () => c.setDimKind(kind)),
        ];
      case Tool.select || Tool.line || Tool.rect || Tool.circle || Tool.pan:
        return const [];
    }
  }

  String? _hint(AppLocalizations l) => switch (controller.tool) {
        Tool.brush => l.brushHint,
        Tool.perspective => l.perspHint,
        final tool when tool.isClickTool => hintText(l, controller.hint),
        _ => null,
      };

  String? _warning(AppLocalizations l) {
    final notice = controller.notice;
    // O comando desconhecido aparece na própria linha de comando.
    if (notice != null && notice != Notice.unknownCommand) {
      return noticeText(l, notice, controller.noticeArg);
    }
    final error = controller.offsetError;
    if (controller.tool == Tool.offset && controller.pickedShape != null && error != null) {
      return offsetErrorText(l, error);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final phone = formFactor(context).isPhone;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final hint = _hint(l);
        final warning = _warning(l);
        final controls = _controls(l);
        if (hint == null && warning == null) return const SizedBox.shrink();
        final error = Theme.of(context).colorScheme.error;

        return SkCard(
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
              if (controls.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  // No celular, uma linha só que rola, para não tapar o desenho.
                  child: phone
                      ? SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final (i, child) in controls.indexed) ...[
                                if (i > 0) const SizedBox(width: 8),
                                child,
                              ],
                            ],
                          ),
                        )
                      : Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: controls,
                        ),
                ),
            ],
          ),
        );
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
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(l.offsetDistance),
        const SizedBox(width: 8),
        SizedBox(
          width: 120,
          child: TextField(
            controller: _text,
            focusNode: _focus,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(suffixText: unit.symbol),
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

/// Linha de comando: completa com Tab e executa com Enter.
///
/// No computador fica sempre visível embaixo do desenho e Enter põe o foco
/// nela; as sugestões abrem por cima do desenho. No toque é [floating]: um
/// cartão que aparece enquanto a barra está aberta.
class CommandLine extends StatefulWidget {
  const CommandLine({super.key, required this.controller, this.floating = false});

  final EditorController controller;
  final bool floating;

  @override
  State<CommandLine> createState() => _CommandLineState();
}

class _CommandLineState extends State<CommandLine> {
  final TextEditingController _text = TextEditingController();
  final FocusNode _focus = FocusNode();
  final OverlayPortalController _portal = OverlayPortalController();
  final LayerLink _link = LayerLink();
  int _historyPos = -1;

  EditorController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
    if (!widget.floating) {
      _portal.show();
      _c.addListener(_onController);
    }
  }

  @override
  void dispose() {
    _c.removeListener(_onController);
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onController() {
    if (_c.commandBarOpen && !_focus.hasFocus) _focus.requestFocus();
  }

  void _onFocus() {
    setState(() {});
    if (widget.floating) return;
    if (_focus.hasFocus) {
      if (!_c.commandBarOpen) _c.openCommandBar();
    } else if (_c.commandBarOpen) {
      _c.closeCommandBar();
    }
  }

  void _close() {
    _historyPos = -1;
    _text.clear();
    if (_c.notice == Notice.unknownCommand) _c.notice = null;
    _c.closeCommandBar();
    _focus.unfocus();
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
      _focus.requestFocus();
      setState(() {});
      return;
    }
    if (result == CommandResult.ok) {
      _commandHistory.remove(value.trim());
      _commandHistory.add(value.trim());
      if (_commandHistory.length > 50) _commandHistory.removeAt(0);
    }
    _close();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _close();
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

  /// Sugestões e o aviso de comando desconhecido; nulo quando não há nada.
  Widget? _suggestions(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    final shortcuts = AppScope.of(context).settings.shortcuts;
    final touch = formFactor(context).touch;
    final found = suggestCommands(_text.text, limit: touch ? 3 : 5);
    final unknown = _c.notice == Notice.unknownCommand
        ? noticeText(l, Notice.unknownCommand, _c.noticeArg)
        : null;
    if (found.isEmpty && unknown == null) return null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, def) in found.indexed)
          Material(
            color: i == 0 ? c.accentTint : Colors.transparent,
            borderRadius: BorderRadius.circular(controlRadius),
            child: InkWell(
              borderRadius: BorderRadius.circular(controlRadius),
              canRequestFocus: false,
              onTap: () {
                _setText('${def.name} ');
                _focus.requestFocus();
              },
              child: SizedBox(
                height: UiMetrics.of(context).menuItem,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    children: [
                      SizedBox(width: 84, child: Text(def.name, style: SkText.strong)),
                      Expanded(
                        child: Text(
                          commandDescription(l, def.id),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SkText.body.copyWith(color: i == 0 ? c.stroke : c.muted),
                        ),
                      ),
                      if (!touch && def.shortcut != null)
                        Text(
                          shortcuts.bindingsOf(def.shortcut!).map((k) => k.label).join(' / '),
                          style: SkText.label.copyWith(color: c.muted),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (unknown != null)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              unknown,
              style: SkText.body.copyWith(color: Theme.of(context).colorScheme.error),
            ),
          )
        else if (!touch)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
            child: Text(l.commandBarKeys, style: SkText.label.copyWith(color: c.muted)),
          ),
      ],
    );
  }

  Widget _field(BuildContext context) {
    final c = CadColors.of(context);
    final l = AppLocalizations.of(context)!;
    return Focus(
      onKeyEvent: _onKey,
      child: Row(
        children: [
          Text('>', style: SkText.strong.copyWith(color: c.accent)),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _text,
              focusNode: _focus,
              autofocus: widget.floating,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.go,
              style: SkText.body,
              decoration: bareDecoration(
                hint: l.commandBarPlaceholder,
                hintStyle: SkText.body.copyWith(color: c.muted),
              ),
              onChanged: (_) {
                _historyPos = -1;
                if (_c.notice == Notice.unknownCommand) _c.notice = null;
                setState(() {});
              },
              onTapOutside: widget.floating ? null : (_) => _focus.unfocus(),
              onSubmitted: (_) => _run(),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    if (widget.floating) {
      final suggestions = _suggestions(context);
      return SkCard(
        padding: const EdgeInsets.all(4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (suggestions != null) ...[
              Flexible(child: SingleChildScrollView(child: suggestions)),
              const Divider(height: 8),
            ],
            Row(
              children: [
                const SizedBox(width: 12),
                Expanded(child: _field(context)),
                SkIconButton(
                  icon: SkIcon.close,
                  tooltip: AppLocalizations.of(context)!.close,
                  size: 44,
                  onPressed: _close,
                ),
              ],
            ),
          ],
        ),
      );
    }

    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: (context) {
          final suggestions =
              _focus.hasFocus && _text.text.isNotEmpty ? _suggestions(context) : null;
          if (suggestions == null) return const SizedBox.shrink();
          return Align(
            alignment: Alignment.topLeft,
            child: CompositedTransformFollower(
              link: _link,
              followerAnchor: Alignment.bottomLeft,
              offset: const Offset(8, -4),
              child: SizedBox(
                width: 440,
                child: TextFieldTapRegion(
                  child: SkCard(padding: const EdgeInsets.all(4), child: suggestions),
                ),
              ),
            ),
          );
        },
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: c.panel,
            border: Border(top: BorderSide(color: c.line)),
          ),
          child: _field(context),
        ),
      ),
    );
  }
}
