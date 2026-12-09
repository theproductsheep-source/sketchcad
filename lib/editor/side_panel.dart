import 'package:flutter/material.dart';

import '../core/document.dart';
import '../core/theme.dart';
import '../l10n/app_localizations.dart';
import '../ui/labels.dart';
import 'editor_controller.dart';

/// Propriedades do objeto selecionado e lista de camadas.
class SidePanel extends StatelessWidget {
  const SidePanel({super.key, required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final doc = controller.document;
        final unit = doc.unit;
        final shape = controller.selected;
        String fmt(double mm) => unit.format(mm, locale);

        Widget field(String label, String value) => Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: c.grid,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(label, style: TextStyle(fontSize: 12, color: c.muted)),
                  Text(value, style: const TextStyle(fontSize: 12)),
                ],
              ),
            );

        Widget heading(String text) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(text, style: TextStyle(fontSize: 12, color: c.muted)),
            );

        return Material(
          color: c.panel,
          child: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              heading(l.properties),
              if (shape == null)
                Text(l.noSelection, style: TextStyle(fontSize: 13, color: c.muted))
              else ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    shapeLabel(l, shape),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                  ),
                ),
                field('X', fmt(shape.bounds.x)),
                field('Y', fmt(shape.bounds.y)),
                field(l.width, fmt(shape.bounds.width)),
                field(l.height, fmt(shape.bounds.height)),
                const SizedBox(height: 4),
                OutlinedButton.icon(
                  onPressed: controller.deleteSelected,
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: Text(l.deleteSelection),
                ),
              ],
              const SizedBox(height: 24),
              heading(l.layers),
              for (var i = 0; i < SketchDocument.layerCount; i++)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  selected: controller.activeLayer == i,
                  selectedColor: c.accent,
                  leading: IconButton(
                    tooltip: layerName(l, i),
                    icon: Icon(
                      doc.layerVisible[i]
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () => controller.setLayerVisible(i, !doc.layerVisible[i]),
                  ),
                  title: Text(layerName(l, i)),
                  trailing: controller.activeLayer == i ? const Icon(Icons.check, size: 18) : null,
                  onTap: () => controller.setActiveLayer(i),
                ),
            ],
          ),
        );
      },
    );
  }
}
