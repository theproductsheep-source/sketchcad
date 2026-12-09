import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../core/shortcuts.dart';
import '../core/theme.dart';
import '../l10n/app_localizations.dart';
import 'labels.dart';

/// Abre a tela de atalhos de teclado.
Future<void> showShortcutsPage(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ShortcutsPage()));

/// Lista todas as ações do editor com seus atalhos. Cada ação aceita vários
/// atalhos; dá para adicionar, remover e restaurar o padrão.
class ShortcutsPage extends StatelessWidget {
  const ShortcutsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    final store = AppScope.of(context).settings.shortcuts;

    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => Scaffold(
        backgroundColor: c.bg,
        appBar: AppBar(
          title: Text(l.shortcuts),
          actions: [
            TextButton.icon(
              onPressed: store.allDefault ? null : store.resetAll,
              icon: const Icon(Icons.restart_alt, size: 18),
              label: Text(l.shortcutRestoreAll),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(l.shortcutsHint, style: TextStyle(fontSize: 13, color: c.muted)),
                ),
                for (final group in ShortcutGroup.values) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 16, bottom: 4),
                    child: Text(
                      groupLabel(l, group),
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                  ),
                  for (final action in AppAction.values.where((a) => a.group == group))
                    _ActionRow(store: store, action: action),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({required this.store, required this.action});

  final ShortcutsStore store;
  final AppAction action;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    final combos = store.bindingsOf(action);

    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
      decoration: BoxDecoration(
        color: c.panel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.line, width: 0.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: 2,
            child: Text(actionLabel(l, action), style: const TextStyle(fontSize: 13)),
          ),
          Expanded(
            flex: 3,
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (combos.isEmpty)
                  Text(l.shortcutNone, style: TextStyle(fontSize: 12, color: c.muted)),
                for (final combo in combos)
                  InputChip(
                    label: Text(combo.label, style: const TextStyle(fontSize: 12)),
                    visualDensity: VisualDensity.compact,
                    onDeleted: () => store.remove(action, combo),
                    deleteButtonTooltipMessage: l.delete,
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: l.shortcutAdd,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add),
            onPressed: () => _capture(context, store, action),
          ),
          IconButton(
            tooltip: l.shortcutRestore,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.restart_alt),
            onPressed: store.isDefault(action) ? null : () => store.resetAction(action),
          ),
        ],
      ),
    );
  }
}

/// Pede uma combinação de teclas e a adiciona a [action].
Future<void> _capture(BuildContext context, ShortcutsStore store, AppAction action) async {
  final l = AppLocalizations.of(context)!;
  KeyCombo? captured;

  final result = await showDialog<KeyCombo>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) {
        final c = CadColors.of(context);
        final combo = captured;
        final conflict = combo == null ? null : store.conflictFor(combo, except: action);
        final already = combo != null && store.bindingsOf(action).contains(combo);

        return AlertDialog(
          title: Text(actionLabel(l, action)),
          content: Focus(
            autofocus: true,
            onKeyEvent: (node, event) {
              if (event is KeyDownEvent) {
                final pressed = KeyCombo.fromEvent(event);
                if (pressed != null) setState(() => captured = pressed);
              }
              return KeyEventResult.handled;
            },
            child: SizedBox(
              width: 320,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.shortcutPress, style: TextStyle(color: c.muted)),
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.accentTint,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      combo?.label ?? '…',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: c.accent,
                      ),
                    ),
                  ),
                  if (conflict != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      l.shortcutConflict(actionLabel(l, conflict)),
                      style: const TextStyle(fontSize: 13, color: Color(0xFFE5484D)),
                    ),
                  ],
                  if (already) ...[
                    const SizedBox(height: 12),
                    Text(l.shortcutAlready, style: TextStyle(fontSize: 13, color: c.muted)),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(l.cancel)),
            FilledButton(
              onPressed: combo == null || already
                  ? null
                  : () => Navigator.pop(dialogContext, combo),
              child: Text(conflict != null ? l.shortcutReplace : l.save),
            ),
          ],
        );
      },
    ),
  );

  if (result != null) store.add(action, result, replaceConflict: true);
}
