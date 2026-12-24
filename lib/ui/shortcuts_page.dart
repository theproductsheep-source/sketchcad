import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../core/shortcuts.dart';
import '../core/theme.dart';
import '../l10n/app_localizations.dart';
import 'adaptive.dart';
import 'controls.dart';
import 'labels.dart';
import 'sk_icons.dart';

/// Abre a janela de atalhos de teclado.
Future<void> showShortcutsPage(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const ShortcutsPage());

/// Lista todas as ações do editor com seus atalhos. Cada ação aceita vários
/// atalhos; dá para adicionar, remover e restaurar o padrão. O atalho novo é
/// capturado numa faixa embaixo, sem abrir outra janela.
class ShortcutsPage extends StatefulWidget {
  const ShortcutsPage({super.key});

  @override
  State<ShortcutsPage> createState() => _ShortcutsPageState();
}

class _ShortcutsPageState extends State<ShortcutsPage> {
  AppAction? _capturing;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    final store = AppScope.of(context).settings.shortcuts;

    Widget groups(Iterable<ShortcutGroup> list) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final group in list) ...[
              Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 4),
                child: Text(groupLabel(l, group), style: SkText.tab),
              ),
              for (final action in AppAction.values.where((a) => a.group == group))
                _ActionRow(
                  store: store,
                  action: action,
                  capturing: _capturing == action,
                  onAdd: () => setState(() => _capturing = action),
                ),
            ],
          ],
        );

    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => SkDialog(
        title: l.shortcuts,
        width: 880,
        scroll: false,
        leadingAction: TextButton(
          onPressed: store.allDefault ? null : store.resetAll,
          child: Text(l.shortcutRestoreAll),
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(context), child: Text(l.done)),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(l.shortcutsHint, style: SkText.body.copyWith(color: c.muted)),
                    LayoutBuilder(
                      builder: (context, box) {
                        const left = [ShortcutGroup.file, ShortcutGroup.tools];
                        final right = ShortcutGroup.values.where((g) => !left.contains(g));
                        if (box.maxWidth < 640) return groups([...left, ...right]);
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: groups(left)),
                            const SizedBox(width: 32),
                            Expanded(child: groups(right)),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
            if (_capturing case final action?)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: _CaptureBar(
                  key: ValueKey(action),
                  store: store,
                  action: action,
                  onDone: () => setState(() => _capturing = null),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.store,
    required this.action,
    required this.capturing,
    required this.onAdd,
  });

  final ShortcutsStore store;
  final AppAction action;
  final bool capturing;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    final combos = store.bindingsOf(action);
    final button = formFactor(context).touch ? 44.0 : 28.0;

    return Row(
      children: [
        Expanded(flex: 2, child: Text(actionLabel(l, action))),
        Expanded(
          flex: 3,
          child: Wrap(
            spacing: 4,
            runSpacing: 4,
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (combos.isEmpty)
                Text(l.shortcutNone, style: SkText.label.copyWith(color: c.muted)),
              for (final combo in combos)
                _KeyChip(label: combo.label, onRemove: () => store.remove(action, combo)),
            ],
          ),
        ),
        SkIconButton(
          icon: SkIcon.add,
          tooltip: l.shortcutAdd,
          size: button,
          iconSize: 20,
          selected: capturing,
          onPressed: onAdd,
        ),
        // Só aparece quando há o que restaurar, mas guarda o lugar.
        Visibility.maintain(
          visible: !store.isDefault(action),
          child: SkIconButton(
            icon: SkIcon.reset,
            tooltip: l.shortcutRestore,
            size: button,
            iconSize: 20,
            onPressed: store.isDefault(action) ? null : () => store.resetAction(action),
          ),
        ),
      ],
    );
  }
}

class _KeyChip extends StatelessWidget {
  const _KeyChip({required this.label, this.onRemove});

  final String label;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    final touch = formFactor(context).touch;
    return Container(
      height: touch ? 36 : 22,
      decoration: BoxDecoration(
        color: c.bg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: c.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: EdgeInsets.only(left: 8, right: onRemove == null ? 8 : 0),
            child: Text(label, style: SkText.label),
          ),
          if (onRemove != null)
            SkIconButton(
              icon: SkIcon.close,
              tooltip: AppLocalizations.of(context)!.delete,
              size: touch ? 34 : 20,
              iconSize: 14,
              onPressed: onRemove,
            ),
        ],
      ),
    );
  }
}

/// Espera a combinação de teclas para [action] e avisa se ela já tem dono.
class _CaptureBar extends StatefulWidget {
  const _CaptureBar({
    super.key,
    required this.store,
    required this.action,
    required this.onDone,
  });

  final ShortcutsStore store;
  final AppAction action;
  final VoidCallback onDone;

  @override
  State<_CaptureBar> createState() => _CaptureBarState();
}

class _CaptureBarState extends State<_CaptureBar> {
  KeyCombo? _combo;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent) {
      final pressed = KeyCombo.fromEvent(event);
      if (pressed != null) setState(() => _combo = pressed);
    }
    return KeyEventResult.handled;
  }

  void _save(KeyCombo combo) {
    widget.store.add(widget.action, combo, replaceConflict: true);
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    final error = Theme.of(context).colorScheme.error;
    final combo = _combo;
    final conflict =
        combo == null ? null : widget.store.conflictFor(combo, except: widget.action);
    final already = combo != null && widget.store.bindingsOf(widget.action).contains(combo);

    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(controlRadius),
          border: Border.all(color: conflict != null ? error : c.accent),
        ),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(actionLabel(l, widget.action), style: SkText.strong),
            if (combo != null) _KeyChip(label: combo.label),
            Text(
              combo == null
                  ? l.shortcutPress
                  : already
                      ? l.shortcutAlready
                      : conflict != null
                          ? l.shortcutConflict(actionLabel(l, conflict))
                          : '',
              style: SkText.body.copyWith(color: c.muted),
            ),
            TextButton(onPressed: widget.onDone, child: Text(l.cancel)),
            OutlinedButton(
              onPressed: combo == null || already ? null : () => _save(combo),
              child: Text(conflict != null ? l.shortcutReplace : l.save),
            ),
          ],
        ),
      ),
    );
  }
}
