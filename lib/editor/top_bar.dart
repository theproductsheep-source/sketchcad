import 'package:flutter/material.dart';

import '../app.dart';
import '../core/shortcuts.dart';
import '../core/theme.dart';
import '../l10n/app_localizations.dart';
import '../ui/adaptive.dart';
import '../ui/controls.dart';
import '../ui/dialogs.dart';
import '../ui/sk_icons.dart';
import 'document_files.dart';
import 'editor_controller.dart';
import 'tool_actions.dart';

/// Painéis que abrem por cima do desenho no tablet e no celular.
enum EditorSheet { layers, properties }

/// O que as barras do editor precisam da tela.
class EditorActions {
  const EditorActions({
    required this.controller,
    required this.tabs,
    required this.files,
    required this.onExport,
    required this.sheet,
    required this.onSheet,
  });

  final EditorController controller;
  final EditorTabs tabs;
  final DocumentFiles files;
  final VoidCallback onExport;

  /// Painel aberto agora, ou nulo.
  final EditorSheet? sheet;

  /// Abre o painel ou, se já estiver aberto, fecha.
  final ValueChanged<EditorSheet> onSheet;

  /// Tudo que muda o que as barras mostram.
  Listenable get changes => Listenable.merge([controller, tabs, files]);
}

/// Barra do topo no computador e no tablet: arquivo, abas da faixa de
/// ferramentas, desfazer, refazer, excluir e os ajustes.
class EditorTopBar extends StatelessWidget {
  const EditorTopBar({super.key, required this.actions});

  final EditorActions actions;

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    final l = AppLocalizations.of(context)!;
    final touch = formFactor(context).touch;
    return Container(
      height: touch ? 56 : 40,
      padding: EdgeInsets.symmetric(horizontal: touch ? 4 : 8),
      decoration: BoxDecoration(
        color: c.panel,
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: ListenableBuilder(
        listenable: actions.changes,
        builder: (context, _) => Row(
          children: [
            if (touch) const BackToHomeButton() else FileMenuButton(actions: actions),
            const SizedBox(width: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 200),
              child: DocumentName(actions: actions),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final tab in EditorTab.values)
                      if (tab != EditorTab.object || actions.controller.selectionCount > 0)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: EditorTabButton(actions: actions, tab: tab),
                        ),
                  ],
                ),
              ),
            ),
            EditButtons(controller: actions.controller),
            if (touch) ...[
              SheetButton(actions: actions, sheet: EditorSheet.layers),
              SheetButton(actions: actions, sheet: EditorSheet.properties),
              FileMenuButton(actions: actions),
            ] else ...[
              SkIconButton(
                icon: SkIcon.theme,
                tooltip: l.toggleTheme,
                onPressed: () => AppScope.of(context).settings.setThemeMode(
                      Theme.of(context).brightness == Brightness.dark
                          ? ThemeMode.light
                          : ThemeMode.dark,
                    ),
              ),
              SkIconButton(
                icon: SkIcon.settings,
                tooltip: l.settings,
                onPressed: () => showSettingsDialog(context),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: actions.onExport, child: Text(l.exportAction)),
            ],
          ],
        ),
      ),
    );
  }
}

class BackToHomeButton extends StatelessWidget {
  const BackToHomeButton({super.key});

  @override
  Widget build(BuildContext context) => SkIconButton(
        icon: SkIcon.back,
        tooltip: AppLocalizations.of(context)!.back,
        onPressed: () => Navigator.of(context).maybePop(),
      );
}

/// Nome do desenho; o ponto mostra que o arquivo ligado está desatualizado.
class DocumentName extends StatelessWidget {
  const DocumentName({super.key, required this.actions});

  final EditorActions actions;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final files = actions.files;
    final name = Text(
      actions.controller.document.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: SkText.strong,
    );
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: name),
        if (files.unsavedToFile)
          Semantics(
            label: l.fileUnsaved,
            child: Container(
              width: 6,
              height: 6,
              margin: const EdgeInsets.only(left: 6),
              decoration: BoxDecoration(
                color: CadColors.of(context).muted,
                shape: BoxShape.circle,
              ),
            ),
          ),
      ],
    );
    final file = files.fileName;
    if (file == null) return row;
    return Tooltip(
      message: files.unsavedToFile ? '$file · ${l.fileUnsaved}' : file,
      child: row,
    );
  }
}

class EditorTabButton extends StatelessWidget {
  const EditorTabButton({super.key, required this.actions, required this.tab});

  final EditorActions actions;
  final EditorTab tab;

  @override
  Widget build(BuildContext context) => SkToggle(
        label: tabLabel(AppLocalizations.of(context)!, tab, actions.controller),
        selected: actions.tabs.tab == tab,
        solid: tab == EditorTab.object,
        style: SkText.tab,
        onTap: () => actions.tabs.open(tab),
      );
}

/// Desfazer, refazer e excluir a seleção; depois, [trailing]. Quebram em mais
/// linhas quando não cabem numa.
class EditButtons extends StatelessWidget {
  const EditButtons({super.key, required this.controller, this.trailing = const []});

  final EditorController controller;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Wrap(
      children: [
        SkIconButton(
          icon: SkIcon.undo,
          tooltip: l.undo,
          action: AppAction.undo,
          onPressed: controller.canUndo ? controller.undo : null,
        ),
        SkIconButton(
          icon: SkIcon.redo,
          tooltip: l.redo,
          action: AppAction.redo,
          onPressed: controller.canRedo ? controller.redo : null,
        ),
        SkIconButton(
          icon: SkIcon.delete,
          tooltip: l.deleteSelection,
          action: AppAction.deleteSelection,
          onPressed: controller.selectionCount == 0 ? null : controller.deleteSelected,
        ),
        ...trailing,
      ],
    );
  }
}

/// Abre ou fecha o painel de camadas ou o de propriedades.
class SheetButton extends StatelessWidget {
  const SheetButton({super.key, required this.actions, required this.sheet});

  final EditorActions actions;
  final EditorSheet sheet;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final layers = sheet == EditorSheet.layers;
    return SkIconButton(
      icon: layers ? SkIcon.layers : SkIcon.properties,
      tooltip: layers ? l.layers : l.properties,
      selected: actions.sheet == sheet,
      onPressed: () => actions.onSheet(sheet),
    );
  }
}

/// Menu Arquivo: salvar, salvar como, exportar e o salvamento automático. No
/// toque é o botão "…" e também abre as configurações.
class FileMenuButton extends StatelessWidget {
  const FileMenuButton({super.key, required this.actions});

  final EditorActions actions;

  Future<void> _open(BuildContext context, bool touch) async {
    final l = AppLocalizations.of(context)!;
    final settings = AppScope.of(context).settings;
    final files = actions.files;
    final action = await showSkMenu<VoidCallback>(
      context,
      [
        if (!touch) ...[
          SkMenuItem(() => Navigator.of(context).maybePop(), l.goHome, icon: SkIcon.home),
          null,
        ],
        SkMenuItem(files.save, l.save, icon: SkIcon.save, hint: touch ? null : 'Ctrl+S'),
        SkMenuItem(
          files.saveAs,
          l.saveAs,
          icon: SkIcon.saveas,
          hint: touch ? null : 'Ctrl+Shift+S',
        ),
        SkMenuItem(
          actions.onExport,
          l.exportMenu,
          icon: SkIcon.exportFile,
          hint: touch ? null : 'Ctrl+E',
        ),
        null,
        SkMenuItem(
          () => settings.setAutosave(!settings.autosave),
          l.fileAutosave,
          icon: SkIcon.autosave,
          checked: settings.autosave,
        ),
        if (touch) ...[
          null,
          SkMenuItem(() => showSettingsDialog(context), l.settings, icon: SkIcon.settings),
        ],
      ],
      minWidth: 240,
    );
    action?.call();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final touch = formFactor(context).touch;
    return Builder(
      builder: (context) => touch
          ? SkIconButton(
              icon: SkIcon.more,
              tooltip: l.menuFile,
              onPressed: () => _open(context, touch),
            )
          : TextButton(
              onPressed: () => _open(context, touch),
              child: Text(l.menuFile, style: SkText.tab),
            ),
    );
  }
}
