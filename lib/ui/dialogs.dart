import 'package:flutter/material.dart';

import '../app.dart';
import '../core/document.dart';
import '../core/library.dart';
import '../core/settings.dart';
import '../core/theme.dart';
import '../core/units.dart';
import '../editor/editor_page.dart';
import '../l10n/app_localizations.dart';
import 'labels.dart';
import 'commands_page.dart';
import 'shortcuts_page.dart';
import 'sk_icons.dart';

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text, style: TextStyle(fontSize: 12, color: CadColors.of(context).muted)),
      );
}

Widget _dialogBody(List<Widget> children) => SingleChildScrollView(
      child: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    );

// ---------------------------------------------------------------- Novo desenho

class _NewRequest {
  const _NewRequest(this.template, this.unit, this.page);

  final TemplateKind template;
  final LengthUnit unit;
  final PageSize page;
}

/// Pergunta modelo, unidade e área de trabalho, cria o desenho e abre o editor.
Future<void> showNewDrawingDialog(
  BuildContext context, {
  TemplateKind initial = TemplateKind.blank,
}) async {
  final scope = AppScope.of(context);
  final l = AppLocalizations.of(context)!;
  final request = await showDialog<_NewRequest>(
    context: context,
    builder: (_) => _NewDrawingDialog(
      initial: initial,
      defaultUnit: scope.settings.defaultUnit,
    ),
  );
  if (request == null || !context.mounted) return;
  final doc = scope.library.createDocument(
    name: l.untitledName(scope.library.count + 1),
    template: request.template,
    unit: request.unit,
    page: request.page,
  );
  await Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => EditorPage(documentId: doc.id)),
  );
}

class _NewDrawingDialog extends StatefulWidget {
  const _NewDrawingDialog({required this.initial, required this.defaultUnit});

  final TemplateKind initial;
  final LengthUnit defaultUnit;

  @override
  State<_NewDrawingDialog> createState() => _NewDrawingDialogState();
}

class _NewDrawingDialogState extends State<_NewDrawingDialog> {
  late TemplateKind _template = widget.initial;
  late LengthUnit _unit = widget.defaultUnit;
  PageSize _page = PageSize.unlimited;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l.newDrawing),
      content: _dialogBody([
        _SectionLabel(l.templateLabel),
        DropdownButton<TemplateKind>(
          isExpanded: true,
          value: _template,
          items: [
            for (final t in TemplateKind.values)
              DropdownMenuItem(value: t, child: Text(templateLabel(l, t))),
          ],
          onChanged: (v) => setState(() => _template = v ?? _template),
        ),
        const SizedBox(height: 12),
        _SectionLabel(l.unitLabel),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<LengthUnit>(
            showSelectedIcon: false,
            segments: [
              for (final u in LengthUnit.values)
                ButtonSegment(value: u, label: Text(u.symbol)),
            ],
            selected: {_unit},
            onSelectionChanged: (s) => setState(() => _unit = s.first),
          ),
        ),
        const SizedBox(height: 12),
        _SectionLabel(l.workArea),
        DropdownButton<PageSize>(
          isExpanded: true,
          value: _page,
          items: [
            for (final p in PageSize.values)
              DropdownMenuItem(value: p, child: Text(areaLabel(l, p))),
          ],
          onChanged: (v) => setState(() => _page = v ?? _page),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        FilledButton(
          onPressed: () => Navigator.pop(context, _NewRequest(_template, _unit, _page)),
          child: Text(l.create),
        ),
      ],
    );
  }
}

// --------------------------------------------------------------- Configurações

/// Idioma, unidade padrão e tema. Usado na tela inicial e no editor.
Future<void> showSettingsDialog(BuildContext context) {
  final parent = context;
  final settings = AppScope.of(context).settings;
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final l = AppLocalizations.of(context)!;
        return AlertDialog(
          title: Text(l.settings),
          content: _dialogBody([
            _SectionLabel(l.language),
            DropdownButton<String>(
              isExpanded: true,
              value: settings.locale.languageCode,
              items: [
                for (final entry in supportedLanguages.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: (v) {
                if (v != null) settings.setLanguage(v);
              },
            ),
            const SizedBox(height: 12),
            _SectionLabel(l.defaultUnit),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<LengthUnit>(
                showSelectedIcon: false,
                segments: [
                  for (final u in LengthUnit.values)
                    ButtonSegment(value: u, label: Text(u.symbol)),
                ],
                selected: {settings.defaultUnit},
                onSelectionChanged: (s) => settings.setDefaultUnit(s.first),
              ),
            ),
            const SizedBox(height: 12),
            _SectionLabel(l.theme),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<ThemeMode>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: ThemeMode.light, label: Text(l.themeLight)),
                  ButtonSegment(value: ThemeMode.dark, label: Text(l.themeDark)),
                  ButtonSegment(value: ThemeMode.system, label: Text(l.themeSystem)),
                ],
                selected: {settings.themeMode},
                onSelectionChanged: (s) => settings.setThemeMode(s.first),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () {
                  Navigator.pop(dialogContext);
                  showShortcutsPage(parent);
                },
                icon: const SkIconView(SkIcon.shortcuts, size: 20),
                label: Text(l.shortcuts),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () {
                  Navigator.pop(dialogContext);
                  showCommandsPage(parent);
                },
                icon: const SkIconView(SkIcon.command, size: 20),
                label: Text(l.commandsOpen),
              ),
            ),
          ]),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(l.done),
            ),
          ],
        );
      },
    ),
  );
}

// ------------------------------------------------------------------------ Ajuda

Future<void> showHelpDialog(BuildContext context) {
  final l = AppLocalizations.of(context)!;
  Widget tip(IconData icon, String text) => ListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        leading: Icon(icon, size: 20),
        title: Text(text),
      );
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(l.helpTitle),
      content: _dialogBody([
        tip(Icons.touch_app_outlined, l.helpTouch),
        tip(Icons.edit_outlined, l.helpPen),
        tip(Icons.mouse_outlined, l.helpMouse),
        tip(Icons.keyboard_outlined, l.helpUndo),
      ]),
      actions: [
        FilledButton(onPressed: () => Navigator.pop(dialogContext), child: Text(l.close)),
      ],
    ),
  );
}

// ------------------------------------------------------------ Ações de um item

enum _ItemAction { pin, rename, duplicate, delete }

Future<void> showItemActions(BuildContext context, RecentItem item) async {
  final l = AppLocalizations.of(context)!;
  final library = AppScope.of(context).library;

  Widget option(_ItemAction action, IconData icon, String label, {bool danger = false}) {
    return Builder(builder: (ctx) {
      final color = danger ? Theme.of(ctx).colorScheme.error : null;
      return SimpleDialogOption(
        onPressed: () => Navigator.pop(ctx, action),
        child: Row(children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 12),
          Text(label, style: TextStyle(color: color)),
        ]),
      );
    });
  }

  final action = await showDialog<_ItemAction>(
    context: context,
    builder: (_) => SimpleDialog(
      title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      children: [
        option(_ItemAction.pin, Icons.push_pin_outlined, item.pinned ? l.unpin : l.pin),
        option(_ItemAction.rename, Icons.edit_outlined, l.rename),
        option(_ItemAction.duplicate, Icons.copy_outlined, l.duplicate),
        option(_ItemAction.delete, Icons.delete_outline, l.delete, danger: true),
      ],
    ),
  );
  if (action == null || !context.mounted) return;

  switch (action) {
    case _ItemAction.pin:
      library.togglePin(item.id);
    case _ItemAction.rename:
      final name = await showDialog<String>(
        context: context,
        builder: (_) => _RenameDialog(initial: item.name),
      );
      if (name != null) library.rename(item.id, name);
    case _ItemAction.duplicate:
      library.duplicate(item.id, l.copyName(item.name));
    case _ItemAction.delete:
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(l.deleteTitle),
          content: Text(l.deleteBody(item.name)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(l.cancel),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(dialogContext).colorScheme.error,
                foregroundColor: Theme.of(dialogContext).colorScheme.onError,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(l.delete),
            ),
          ],
        ),
      );
      if (confirmed ?? false) library.delete(item.id);
  }
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.initial});

  final String initial;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final TextEditingController _controller = TextEditingController(text: widget.initial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: widget.initial.length);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    Navigator.pop(context, text.isEmpty ? null : text);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l.renameTitle),
      content: SizedBox(
        width: 320,
        child: TextField(
          controller: _controller,
          autofocus: true,
          decoration: InputDecoration(labelText: l.nameLabel),
          onSubmitted: (_) => _submit(),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        FilledButton(onPressed: _submit, child: Text(l.save)),
      ],
    );
  }
}
