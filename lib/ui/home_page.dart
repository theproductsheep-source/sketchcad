import 'dart:convert';

import 'package:flutter/material.dart';

import '../app.dart';
import '../core/document.dart';
import '../core/file_service.dart' show PickedFile;
import '../core/import_dxf.dart';
import '../core/skcad_file.dart';
import '../core/library.dart';
import '../core/theme.dart';
import '../editor/editor_page.dart';
import '../l10n/app_localizations.dart';
import 'adaptive.dart';
import 'commands_page.dart';
import 'controls.dart';
import 'dialogs.dart';
import 'labels.dart';
import 'shortcuts_page.dart';
import 'sk_icons.dart';
import 'thumbnail.dart';

/// Tela inicial: novo desenho, abrir arquivo, modelos e desenhos recentes.
/// No computador, no tablet e no celular deitado há uma barra lateral; no
/// celular em pé, as ações ficam embaixo e os recentes em lista.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    final format = formFactor(context);
    final main = _MainArea(
      query: _query,
      onQueryChanged: (v) => setState(() => _query = v),
    );
    if (format == FormFactor.phonePortrait) {
      return Scaffold(
        body: SafeArea(
          child: Column(
            children: [const _PhoneHeader(), Expanded(child: main), const _PhoneActions()],
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: c.panel,
      body: SafeArea(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: format.isPhone ? 208 : 232, child: const _Sidebar()),
            const VerticalDivider(width: 1),
            Expanded(child: ColoredBox(color: c.bg, child: main)),
          ],
        ),
      ),
    );
  }
}

Future<void> _openFile(BuildContext context) async {
  final scope = AppScope.of(context);
  final l = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  void say(String text) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  final PickedFile? picked;
  try {
    picked = await scope.files.pickOpen();
  } on Object catch (e) {
    say(l.fileOpenFailed('$e'));
    return;
  }
  if (picked == null) return;

  final baseName = picked.name.contains('.')
      ? picked.name.substring(0, picked.name.lastIndexOf('.'))
      : picked.name;
  try {
    switch (picked.extension) {
      case skcadExtension:
        final doc = decodeSkcad(utf8.decode(picked.bytes, allowMalformed: true), fallbackName: baseName);
        final path = picked.path;
        final linked = path == null ? null : scope.library.itemByPath(path);
        final inApp = linked == null ? null : scope.library.loadDocument(linked.id);
        var useFile = true;
        if (linked != null && inApp != null && !inApp.sameContentAs(doc)) {
          if (!context.mounted) return;
          final answer = await showReopenDialog(context, item: linked, file: picked);
          if (answer == null) return;
          useFile = answer;
        }
        final id = useFile ? scope.library.importDocument(doc, path: path).id : linked!.id;
        await navigator.push(
          MaterialPageRoute<void>(builder: (_) => EditorPage(documentId: id)),
        );
      case 'dxf':
        final result = importDxf(picked.bytes, name: baseName);
        if (result.imported == 0) {
          say(l.dxfImportEmpty);
          return;
        }
        final saved = scope.library.importDocument(result.document);
        if (result.skipped.isEmpty) {
          say(l.dxfImportOk(result.imported));
        } else {
          final skipped = result.skipped.entries.map((e) => '${e.key} (${e.value})').join(', ');
          say(l.dxfImportReport(result.imported, skipped));
        }
        await navigator.push(
          MaterialPageRoute<void>(builder: (_) => EditorPage(documentId: saved.id)),
        );
      default:
        say(l.fileOpenUnsupported);
    }
  } on SkcadException catch (e) {
    say(l.fileOpenFailed(e.message));
  } on DxfException catch (e) {
    say(l.fileOpenFailed(e.message));
  } on Object catch (e) {
    say(l.fileOpenFailed('$e'));
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    return LayoutBuilder(
      // Em telas baixas (celular deitado) a barra rola em vez de cortar.
      builder: (context, box) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('SketchCAD', style: SkText.title),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => showNewDrawingDialog(context),
                      child: Text(l.newDrawing),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () => _openFile(context),
                      child: Text(l.openFile),
                    ),
                    const SizedBox(height: 8),
                    Text(l.openFileFormats, style: SkText.label.copyWith(color: c.muted)),
                    const SizedBox(height: 16),
                  ],
                ),
                Column(
                  children: [
                    LinkRow(
                      icon: SkIcon.help,
                      label: l.help,
                      onTap: () => showHelpDialog(context),
                    ),
                    LinkRow(
                      icon: SkIcon.command,
                      label: l.commandsOpen,
                      onTap: () => showCommandsPage(context),
                    ),
                    LinkRow(
                      icon: SkIcon.shortcuts,
                      label: l.shortcuts,
                      onTap: () => showShortcutsPage(context),
                    ),
                    LinkRow(
                      icon: SkIcon.settings,
                      label: l.settings,
                      onTap: () => showSettingsDialog(context),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Nome do app, ajuda e configurações (de onde se abrem comandos e atalhos).
class _PhoneHeader extends StatelessWidget {
  const _PhoneHeader();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
      child: Row(
        children: [
          const Expanded(child: Text('SketchCAD', style: SkText.title)),
          SkIconButton(
            icon: SkIcon.help,
            tooltip: l.help,
            onPressed: () => showHelpDialog(context),
          ),
          SkIconButton(
            icon: SkIcon.settings,
            tooltip: l.settings,
            onPressed: () => showSettingsDialog(context),
          ),
        ],
      ),
    );
  }
}

class _PhoneActions extends StatelessWidget {
  const _PhoneActions();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: c.panel,
        border: Border(top: BorderSide(color: c.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(onPressed: () => _openFile(context), child: Text(l.openFile)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton(
              onPressed: () => showNewDrawingDialog(context),
              child: Text(l.newDrawing),
            ),
          ),
        ],
      ),
    );
  }
}

class _MainArea extends StatelessWidget {
  const _MainArea({required this.query, required this.onQueryChanged});

  final String query;
  final ValueChanged<String> onQueryChanged;

  @override
  Widget build(BuildContext context) {
    final library = AppScope.of(context).library;
    final l = AppLocalizations.of(context)!;
    final format = formFactor(context);
    final list = format == FormFactor.phonePortrait;
    final pad = format.isPhone ? 16.0 : 24.0;

    return ListenableBuilder(
      listenable: library,
      builder: (context, _) {
        final all = library.items;
        final q = query.trim().toLowerCase();
        final items =
            q.isEmpty ? all : all.where((i) => i.name.toLowerCase().contains(q)).toList();

        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(pad, format.isPhone ? 8 : pad, pad, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: list ? double.infinity : 400),
                      child: TextField(
                        onChanged: onQueryChanged,
                        decoration: searchDecoration(context, l.searchDrawings)
                            .copyWith(fillColor: CadColors.of(context).bg),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(l.templates, style: SkText.tab),
                    const SizedBox(height: 12),
                    const _Templates(),
                    const SizedBox(height: 24),
                    if (items.isNotEmpty || q.isNotEmpty) Text(l.recent, style: SkText.tab),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
            if (items.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _EmptyState(searching: all.isNotEmpty),
              )
            else if (list)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(pad, 0, 4, pad),
                sliver: SliverList.builder(
                  itemCount: items.length,
                  itemBuilder: (_, i) => _RecentRow(item: items[i]),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(pad, 0, pad, pad),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 336,
                    mainAxisSpacing: 16,
                    crossAxisSpacing: 16,
                    mainAxisExtent: 190,
                  ),
                  itemCount: items.length,
                  itemBuilder: (_, i) => _RecentCard(item: items[i]),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Os quatro modelos: numa linha só ou, sem espaço, em duas colunas.
class _Templates extends StatelessWidget {
  const _Templates();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final columns = box.maxWidth >= 640 ? 4 : 2;
        final gap = columns == 4 ? 16.0 : 8.0;
        // Arredondado para baixo: uma fração a mais já quebraria a linha.
        final width = ((box.maxWidth - gap * (columns - 1)) / columns).floorToDouble();
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final template in TemplateKind.values)
              SizedBox(
                width: width,
                height: 56,
                child: _CardSurface(
                  onTap: () => showNewDrawingDialog(context, initial: template),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        SkIconView(templateIcon(template), color: c.stroke),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            templateLabel(l, template),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SkText.strong,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _CardSurface extends StatelessWidget {
  const _CardSurface({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    return Material(
      color: c.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(surfaceRadius),
        side: BorderSide(color: c.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: child),
    );
  }
}

void _openDrawing(BuildContext context, RecentItem item) => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => EditorPage(documentId: item.id)),
    );

/// Nome, data e unidade de um desenho, com o alfinete e o botão "…".
class _RecentInfo extends StatelessWidget {
  const _RecentInfo({required this.item});

  final RecentItem item;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    final locale = AppScope.of(context).settings.localeTag;
    final touch = formFactor(context).touch;
    return Row(
      children: [
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SkText.strong,
              ),
              Text(
                '${modifiedLabel(l, item.modified, locale)} · ${item.unit.symbol}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SkText.label.copyWith(color: c.muted),
              ),
            ],
          ),
        ),
        if (item.pinned) SkIconView(SkIcon.pin, size: 18, color: c.accent),
        Builder(
          builder: (context) => SkIconButton(
            icon: SkIcon.more,
            tooltip: l.moreOptions,
            size: touch ? 44 : 32,
            iconSize: 20,
            onPressed: () => showItemActions(context, item),
          ),
        ),
      ],
    );
  }
}

class _RecentCard extends StatelessWidget {
  const _RecentCard({required this.item});

  final RecentItem item;

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    final doc = AppScope.of(context).library.loadDocument(item.id);
    return _CardSurface(
      onTap: () => _openDrawing(context, item),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ColoredBox(
              color: c.canvas,
              child: doc == null ? null : CustomPaint(painter: ThumbnailPainter(doc, c)),
            ),
          ),
          const Divider(),
          SizedBox(
            height: 48,
            child: Padding(
              padding: const EdgeInsets.only(left: 12, right: 4),
              child: _RecentInfo(item: item),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecentRow extends StatelessWidget {
  const _RecentRow({required this.item});

  final RecentItem item;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(controlRadius),
        onTap: () => _openDrawing(context, item),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              DrawingThumbnail(
                document: AppScope.of(context).library.loadDocument(item.id),
                width: 80,
                height: 52,
              ),
              const SizedBox(width: 12),
              Expanded(child: _RecentInfo(item: item)),
            ],
          ),
        ),
      );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.searching});

  /// Verdadeiro quando existem desenhos, mas a busca não achou nenhum.
  final bool searching;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final muted = SkText.body.copyWith(color: CadColors.of(context).muted);
    if (searching) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Text(l.noResults, style: muted),
      );
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SkIconView(SkIcon.newDoc, size: 40),
            const SizedBox(height: 12),
            Text(l.emptyTitle, textAlign: TextAlign.center, style: SkText.title),
            const SizedBox(height: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 280),
              child: Text(l.emptyBody, textAlign: TextAlign.center, style: muted),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => showNewDrawingDialog(context),
              child: Text(l.newDrawing),
            ),
          ],
        ),
      ),
    );
  }
}
