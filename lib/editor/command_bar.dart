import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../core/commands.dart';
import '../core/theme.dart';
import '../l10n/app_localizations.dart';
import '../ui/adaptive.dart';
import '../ui/controls.dart';
import '../ui/labels.dart';
import '../ui/sk_icons.dart';
import 'editor_controller.dart';
import 'tool_options.dart';

final List<String> _commandHistory = [];

/// Camadas flutuantes sobre o canvas: a dica da ferramenta (em cima) e, no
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
        slot(Alignment.topCenter, ToolHintCard(controller: controller)),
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
    } else {
      _takeSeed();
    }
  }

  /// O número que abriu a barra (digitado durante a modificação) já entra
  /// no campo.
  void _takeSeed() {
    final seed = _c.commandBarSeed;
    if (seed == null) return;
    _c.commandBarSeed = null;
    _setText(seed);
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
    if (_c.commandBarOpen) _takeSeed();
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

  /// O campo; no computador, com a instrução da ferramenta ativa na frente.
  Widget _field(BuildContext context) {
    final c = CadColors.of(context);
    final l = AppLocalizations.of(context)!;
    final hint = widget.floating ? null : toolHint(l, _c);
    return Focus(
      onKeyEvent: _onKey,
      child: Row(
        children: [
          Text('>', style: SkText.strong.copyWith(color: c.accent)),
          const SizedBox(width: 8),
          if (hint != null) ...[
            Flexible(
              child: Text(
                '$hint:',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SkText.strong,
              ),
            ),
            const SizedBox(width: 8),
          ],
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
                hint: hint == null ? l.commandBarPlaceholder : null,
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
          child: ListenableBuilder(
            listenable: _c,
            builder: (context, _) => _field(context),
          ),
        ),
      ),
    );
  }
}
