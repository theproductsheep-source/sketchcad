import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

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
import 'dialogs.dart';
import 'labels.dart';
import 'commands_page.dart';
import 'shortcuts_page.dart';
import 'thumbnail.dart';
import 'sk_icons.dart';

/// Tela inicial: novo desenho, abrir arquivo, modelos e desenhos recentes.
/// Três layouts: desktop (barra lateral), celular vertical (cabeçalho no topo)
/// e celular horizontal (barra lateral estreita).
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final formFactor = formFactorOf(box.biggest);
            final main = _MainArea(
              formFactor: formFactor,
              query: _query,
              onQueryChanged: (v) => setState(() => _query = v),
            );
            if (formFactor == FormFactor.phonePortrait) {
              return Column(children: [const _PortraitHeader(), Expanded(child: main)]);
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: formFactor == FormFactor.desktop ? 232 : 200,
                  child: const _Sidebar(),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: main),
              ],
            );
          },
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
        final saved = scope.library.importDocument(doc, path: picked.path);
        await navigator.push(
          MaterialPageRoute<void>(builder: (_) => EditorPage(documentId: saved.id)),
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

class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.straighten, color: c.accent, size: 22),
        const SizedBox(width: 8),
        const Text('SketchCAD', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
      ],
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    return Container(
      color: c.panel,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Logo(),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => showNewDrawingDialog(context),
            icon: const Icon(Icons.add),
            label: Text(l.newDrawing),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => _openFile(context),
            style: OutlinedButton.styleFrom(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
            child: Row(
              children: [
                const SkIconView(SkIcon.open, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(l.openFile, maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text(
                        l.openFileFormats,
                        style: TextStyle(fontSize: 11, color: c.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          _FooterButton(
            icon: null,
            label: l.help,
            onTap: () => showHelpDialog(context),
          ),
          _FooterButton(
            icon: SkIcon.command,
            label: l.commandsOpen,
            onTap: () => showCommandsPage(context),
          ),
          _FooterButton(
            icon: SkIcon.shortcuts,
            label: l.shortcuts,
            onTap: () => showShortcutsPage(context),
          ),
          _FooterButton(
            icon: SkIcon.settings,
            label: l.settings,
            onTap: () => showSettingsDialog(context),
          ),
        ],
      ),
    );
  }
}

class _FooterButton extends StatelessWidget {
  const _FooterButton({required this.icon, required this.label, required this.onTap});

  final SkIcon? icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onTap,
      icon: icon == null ? const Icon(Icons.help_outline, size: 20) : SkIconView(icon!, size: 20),
      label: Text(label),
      style: TextButton.styleFrom(
        alignment: Alignment.centerLeft,
        foregroundColor: CadColors.of(context).muted,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      ),
    );
  }
}

class _PortraitHeader extends StatelessWidget {
  const _PortraitHeader();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 12),
      decoration: BoxDecoration(
        color: c.panel,
        border: Border(bottom: BorderSide(color: c.line, width: 0.5)),
      ),
      child: Column(
        children: [
          IconButtonTheme(
            data: IconButtonThemeData(
              style: IconButton.styleFrom(iconSize: UiMetrics.of(context).barIcon),
            ),
            child: Row(
            children: [
              const _Logo(),
              const Spacer(),
              IconButton(
                tooltip: l.help,
                icon: const Icon(Icons.help_outline),
                onPressed: () => showHelpDialog(context),
              ),
              IconButton(
                tooltip: l.commandsOpen,
                icon: const SkIconView(SkIcon.command),
                onPressed: () => showCommandsPage(context),
              ),
              IconButton(
                tooltip: l.shortcuts,
                icon: const SkIconView(SkIcon.shortcuts),
                onPressed: () => showShortcutsPage(context),
              ),
              IconButton(
                tooltip: l.settings,
                icon: const SkIconView(SkIcon.settings),
                onPressed: () => showSettingsDialog(context),
              ),
            ],
          )),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => showNewDrawingDialog(context),
                    icon: const Icon(Icons.add, size: 20),
                    label: Text(l.newDrawing, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _openFile(context),
                    icon: const SkIconView(SkIcon.open, size: 20),
                    label: Text(l.openFile, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MainArea extends StatelessWidget {
  const _MainArea({
    required this.formFactor,
    required this.query,
    required this.onQueryChanged,
  });

  final FormFactor formFactor;
  final String query;
  final ValueChanged<String> onQueryChanged;

  @override
  Widget build(BuildContext context) {
    final library = AppScope.of(context).library;
    final l = AppLocalizations.of(context)!;
    final pad = formFactor == FormFactor.desktop ? 20.0 : 12.0;

    return ListenableBuilder(
      listenable: library,
      builder: (context, _) {
        final all = library.items;
        final q = query.trim().toLowerCase();
        final items = q.isEmpty
            ? all
            : all.where((i) => i.name.toLowerCase().contains(q)).toList();

        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(pad, pad, pad, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      onChanged: onQueryChanged,
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: l.searchDrawings,
                        prefixIcon: const Icon(Icons.search, size: 20),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: CadColors.of(context).line),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _SectionTitle(l.templates),
                    const SizedBox(height: 8),
                    const _TemplateRow(),
                    const SizedBox(height: 16),
                    _SectionTitle(l.recent),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
            if (items.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _EmptyState(searching: all.isNotEmpty),
              )
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(pad, 0, pad, pad),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 220,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.05,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, i) => _RecentCard(item: items[i]),
                    childCount: items.length,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: TextStyle(fontSize: 12, color: CadColors.of(context).muted));
}

class _TemplateRow extends StatelessWidget {
  const _TemplateRow();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    return SizedBox(
      height: 72,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: TemplateKind.values.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final template = TemplateKind.values[i];
          return SizedBox(
            width: 108,
            child: Material(
              color: c.panel,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: c.line, width: 0.5),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => showNewDrawingDialog(context, initial: template),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Icon(templateIcon(template), color: c.accent, size: 20),
                      Text(
                        templateLabel(l, template),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _RecentCard extends StatelessWidget {
  const _RecentCard({required this.item});

  final RecentItem item;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    final doc = scope.library.loadDocument(item.id);
    final date = DateFormat.MMMd(scope.settings.localeTag).format(item.modified);

    return Material(
      color: c.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: c.line, width: 0.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => EditorPage(documentId: item.id)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (doc != null)
                    CustomPaint(painter: ThumbnailPainter(doc, c))
                  else
                    ColoredBox(color: c.canvas),
                  if (item.pinned)
                    Positioned(
                      left: 6,
                      top: 6,
                      child: Icon(Icons.push_pin_outlined, size: 16, color: c.accent),
                    ),
                  Positioned(
                    right: 0,
                    top: 0,
                    child: IconButton(
                      tooltip: l.moreOptions,
                      iconSize: 20,
                      icon: const Icon(Icons.more_horiz),
                      onPressed: () => showItemActions(context, item),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13),
                  ),
                  Text(
                    '$date · ${item.unit.symbol}',
                    style: TextStyle(fontSize: 11, color: c.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.searching});

  /// Verdadeiro quando existem desenhos, mas a busca não achou nenhum.
  final bool searching;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);

    if (searching) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Text(l.noResults, style: TextStyle(color: c.muted)),
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 28,
              backgroundColor: c.accentTint,
              child: Icon(Icons.straighten, color: c.accent, size: 28),
            ),
            const SizedBox(height: 12),
            Text(
              l.emptyTitle,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 280),
              child: Text(
                l.emptyBody,
                textAlign: TextAlign.center,
                style: TextStyle(color: c.muted),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => showNewDrawingDialog(context),
              icon: const Icon(Icons.add),
              label: Text(l.newDrawing),
            ),
          ],
        ),
      ),
    );
  }
}
