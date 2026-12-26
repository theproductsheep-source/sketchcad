import 'package:flutter/material.dart';

import '../app.dart';
import '../core/document.dart';
import '../core/file_service.dart' show PickedFile;
import '../core/library.dart';
import '../core/settings.dart';
import '../core/theme.dart';
import '../core/units.dart';
import '../editor/editor_page.dart';
import '../l10n/app_localizations.dart';
import 'adaptive.dart';
import 'commands_page.dart';
import 'controls.dart';
import 'labels.dart';
import 'shortcuts_page.dart';
import 'sk_icons.dart';

/// Um campo da janela: rótulo em cima do controle.
Widget _field(String label, Widget control) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [SkLabel(label), control],
      ),
    );

// ---------------------------------------------------------------- Novo desenho

class _NewRequest {
  const _NewRequest(this.name, this.template, this.unit, this.page);

  final String name;
  final TemplateKind template;
  final LengthUnit unit;
  final PageSize page;
}

/// Pergunta nome, modelo, unidade e área de trabalho, cria o desenho e abre o editor.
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
      suggestedName: l.untitledName(scope.library.count + 1),
      defaultUnit: scope.settings.defaultUnit,
    ),
  );
  if (request == null || !context.mounted) return;
  final doc = scope.library.createDocument(
    name: request.name,
    template: request.template,
    unit: request.unit,
    page: request.page,
  );
  await Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => EditorPage(documentId: doc.id)),
  );
}

class _NewDrawingDialog extends StatefulWidget {
  const _NewDrawingDialog({
    required this.initial,
    required this.suggestedName,
    required this.defaultUnit,
  });

  final TemplateKind initial;
  final String suggestedName;
  final LengthUnit defaultUnit;

  @override
  State<_NewDrawingDialog> createState() => _NewDrawingDialogState();
}

class _NewDrawingDialogState extends State<_NewDrawingDialog> {
  late TemplateKind _template = widget.initial;
  late LengthUnit _unit = widget.defaultUnit;
  PageSize _page = PageSize.unlimited;
  late final _name = TextEditingController(text: widget.suggestedName);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _create() {
    final typed = _name.text.trim();
    final name = typed.isEmpty ? widget.suggestedName : typed;
    Navigator.pop(context, _NewRequest(name, _template, _unit, _page));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return SkDialog(
      title: l.newDrawing,
      actions: [
        OutlinedButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        FilledButton(onPressed: _create, child: Text(l.create)),
      ],
      child: Column(
        children: [
          _field(l.nameLabel, TextField(controller: _name, onSubmitted: (_) => _create())),
          _field(
            l.templateLabel,
            SkSelect<TemplateKind>(
              value: _template,
              options: {for (final t in TemplateKind.values) t: templateLabel(l, t)},
              onChanged: (v) => setState(() => _template = v),
            ),
          ),
          _field(
            l.unitLabel,
            SkSegmented<LengthUnit>(
              value: _unit,
              options: {for (final u in LengthUnit.values) u: u.symbol},
              onChanged: (v) => setState(() => _unit = v),
            ),
          ),
          _field(
            l.workArea,
            SkSelect<PageSize>(
              value: _page,
              options: {for (final p in PageSize.values) p: areaLabel(l, p)},
              onChanged: (v) => setState(() => _page = v),
            ),
          ),
        ],
      ),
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
        void openPage(Future<void> Function(BuildContext) show) {
          Navigator.pop(dialogContext);
          show(parent);
        }

        return SkDialog(
          title: l.settings,
          actions: [
            FilledButton(onPressed: () => Navigator.pop(dialogContext), child: Text(l.done)),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _field(
                l.language,
                SkSelect<String>(
                  value: settings.locale.languageCode,
                  options: supportedLanguages,
                  onChanged: settings.setLanguage,
                ),
              ),
              _field(
                l.defaultUnit,
                SkSegmented<LengthUnit>(
                  value: settings.defaultUnit,
                  options: {for (final u in LengthUnit.values) u: u.symbol},
                  onChanged: settings.setDefaultUnit,
                ),
              ),
              _field(
                l.theme,
                SkSegmented<ThemeMode>(
                  value: settings.themeMode,
                  options: {
                    ThemeMode.light: l.themeLight,
                    ThemeMode.dark: l.themeDark,
                    ThemeMode.system: l.themeSystem,
                  },
                  onChanged: settings.setThemeMode,
                ),
              ),
              LinkRow(
                icon: SkIcon.shortcuts,
                label: l.shortcuts,
                onTap: () => openPage(showShortcutsPage),
              ),
              LinkRow(
                icon: SkIcon.command,
                label: l.commandsOpen,
                onTap: () => openPage(showCommandsPage),
              ),
            ],
          ),
        );
      },
    ),
  );
}

// ------------------------------------------------------------------------ Ajuda

Future<void> showHelpDialog(BuildContext context) {
  Widget tip(SkIcon icon, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            SkIconView(icon),
            const SizedBox(width: 12),
            Expanded(child: Text(text)),
          ],
        ),
      );
  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final l = AppLocalizations.of(dialogContext)!;
      return SkDialog(
        title: l.helpTitle,
        actions: [
          FilledButton(onPressed: () => Navigator.pop(dialogContext), child: Text(l.close)),
        ],
        child: Column(
          children: [
            tip(SkIcon.tipTouch, l.helpTouch),
            tip(SkIcon.tipPen, l.helpPen),
            tip(SkIcon.tipMouse, l.helpMouse),
            tip(SkIcon.tipKeyboard, l.helpUndo),
          ],
        ),
      );
    },
  );
}

/// Linha com ícone e nome que leva a outra janela.
class LinkRow extends StatelessWidget {
  const LinkRow({super.key, required this.icon, required this.label, required this.onTap});

  final SkIcon icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(controlRadius),
        onTap: onTap,
        child: SizedBox(
          height: UiMetrics.of(context).control,
          child: Row(
            children: [
              const SizedBox(width: 8),
              SkIconView(icon, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SkText.strong,
                ),
              ),
            ],
          ),
        ),
      );
}

// ------------------------------------------------------------ Ações de um item

enum _ItemAction { pin, rename, duplicate, delete }

/// Pergunta qual versão abrir quando o arquivo [file] já está ligado ao
/// desenho [item] e os dois estão diferentes. Verdadeiro para a do arquivo,
/// falso para a do app e nulo se a pessoa desistir de abrir.
Future<bool?> showReopenDialog(
  BuildContext context, {
  required RecentItem item,
  required PickedFile file,
}) =>
    showDialog<bool>(
      context: context,
      builder: (context) {
        final l = AppLocalizations.of(context)!;
        final locale = AppScope.of(context).settings.localeTag;
        final modified = file.modified;
        return SkDialog(
          title: l.reopenTitle,
          width: 440,
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l.reopenUseFile),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l.reopenUseApp),
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l.reopenBody(file.name)),
              const SizedBox(height: 12),
              Text(l.reopenInApp(modifiedLabel(l, item.modified, locale))),
              if (modified != null) Text(l.reopenInFile(modifiedLabel(l, modified, locale))),
            ],
          ),
        );
      },
    );

/// Menu "…" de um desenho, colado no botão de [context].
Future<void> showItemActions(BuildContext context, RecentItem item) async {
  final l = AppLocalizations.of(context)!;
  final library = AppScope.of(context).library;

  final action = await showSkMenu<_ItemAction>(context, [
    SkMenuItem(_ItemAction.pin, item.pinned ? l.unpin : l.pin, icon: SkIcon.pin),
    SkMenuItem(_ItemAction.rename, l.rename, icon: SkIcon.rename),
    SkMenuItem(_ItemAction.duplicate, l.duplicate, icon: SkIcon.duplicate),
    null,
    SkMenuItem(_ItemAction.delete, l.delete, icon: SkIcon.delete, danger: true),
  ]);
  if (action == null || !context.mounted) return;

  switch (action) {
    case _ItemAction.pin:
      library.togglePin(item.id);
    case _ItemAction.rename:
      final name = await promptNameDialog(context, title: l.renameTitle, initial: item.name);
      if (name != null) library.rename(item.id, name);
    case _ItemAction.duplicate:
      library.duplicate(item.id, l.copyName(item.name));
    case _ItemAction.delete:
      final confirmed = await confirmDialog(
        context,
        title: l.deleteTitle,
        body: l.deleteBody(item.name),
        confirm: l.delete,
      );
      if (confirmed) library.delete(item.id);
  }
}
