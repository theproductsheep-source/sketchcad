import 'package:flutter/material.dart';

import '../app.dart';
import '../core/library.dart';
import '../core/theme.dart';
import '../l10n/app_localizations.dart';
import '../ui/controls.dart';
import '../ui/labels.dart';
import '../ui/sk_icons.dart';
import '../ui/thumbnail.dart';
import 'editor_controller.dart';
import 'layers.dart';
import 'properties.dart' show PanelSection;

/// Painel fixo à esquerda no computador: camadas e a lista de desenhos.
class LeftPanel extends StatelessWidget {
  const LeftPanel({super.key, required this.controller, required this.onOpenDrawing});

  final EditorController controller;

  /// Troca o desenho aberto pelo de identificação dada.
  final ValueChanged<String> onOpenDrawing;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    final library = AppScope.of(context).library;
    return Material(
      color: c.panel,
      child: ListenableBuilder(
        listenable: Listenable.merge([controller, library]),
        builder: (context, _) {
          final canRemove = controller.document.layerCount > 1;
          return ListView(
            children: [
              PanelSection(
                key: const ValueKey('layers'),
                title: l.layers,
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                actions: [
                  SkIconButton(
                    icon: SkIcon.layerAdd,
                    tooltip: l.layerAdd,
                    size: 28,
                    iconSize: 20,
                    onPressed: controller.addLayer,
                  ),
                  SkIconButton(
                    icon: SkIcon.layerRemove,
                    tooltip: canRemove ? l.layerRemove : l.layerLastOne,
                    size: 28,
                    iconSize: 20,
                    onPressed: canRemove
                        ? () => removeLayer(context, controller, controller.activeLayer)
                        : null,
                  ),
                ],
                child: LayerList(controller: controller),
              ),
              const Divider(),
              PanelSection(
                key: const ValueKey('drawings'),
                title: l.drawings,
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: Column(
                  children: [
                    for (final item in library.items)
                      _DrawingRow(
                        item: item,
                        open: item.id == controller.document.id,
                        onTap: () => onOpenDrawing(item.id),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _DrawingRow extends StatelessWidget {
  const _DrawingRow({required this.item, required this.open, required this.onTap});

  final RecentItem item;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    final scope = AppScope.of(context);
    return Semantics(
      selected: open,
      child: Material(
        color: open ? c.accentTint : Colors.transparent,
        borderRadius: BorderRadius.circular(controlRadius),
        child: InkWell(
          borderRadius: BorderRadius.circular(controlRadius),
          onTap: open ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: [
                DrawingThumbnail(
                  document: scope.library.loadDocument(item.id),
                  width: 38,
                  height: 28,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SkText.strong,
                      ),
                      Text(
                        modifiedLabel(l, item.modified, scope.settings.localeTag),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SkText.label.copyWith(color: c.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
