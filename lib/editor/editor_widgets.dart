import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/units.dart';
import '../l10n/app_localizations.dart';
import '../ui/dialogs.dart';
import '../ui/labels.dart';
import 'editor_controller.dart';

/// Barra superior do editor: voltar, nome, desfazer/refazer, painel e ajustes.
class EditorTopBar extends StatelessWidget {
  const EditorTopBar({
    super.key,
    required this.controller,
    required this.showPanelButton,
    this.onPanel,
  });

  final EditorController controller;
  final bool showPanelButton;
  final VoidCallback? onPanel;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: c.panel,
        border: Border(bottom: BorderSide(color: c.line, width: 0.5)),
      ),
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => Row(
          children: [
            IconButton(
              tooltip: l.back,
              icon: const Icon(Icons.arrow_back),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    controller.document.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                  ),
                  Text(
                    '${toolLabel(l, controller.tool)} · ${controller.document.unit.symbol}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: c.muted),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: l.undo,
              icon: const Icon(Icons.undo),
              onPressed: controller.canUndo ? controller.undo : null,
            ),
            IconButton(
              tooltip: l.redo,
              icon: const Icon(Icons.redo),
              onPressed: controller.canRedo ? controller.redo : null,
            ),
            if (showPanelButton)
              IconButton(
                tooltip: l.panel,
                icon: const Icon(Icons.view_sidebar_outlined),
                onPressed: onPanel,
              ),
            IconButton(
              tooltip: l.settings,
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => showSettingsDialog(context),
            ),
          ],
        ),
      ),
    );
  }
}

/// Paleta de ferramentas: coluna à esquerda (desktop e celular horizontal)
/// ou barra com rótulos embaixo (celular vertical).
class ToolPalette extends StatelessWidget {
  const ToolPalette({super.key, required this.controller, required this.horizontal});

  final EditorController controller;
  final bool horizontal;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final buttons = [
          for (final tool in Tool.values)
            _ToolButton(
              tool: tool,
              label: toolLabel(l, tool),
              selected: controller.tool == tool,
              showLabel: horizontal,
              onTap: () => controller.setTool(tool),
            ),
        ];
        if (horizontal) {
          return Container(
            height: 64,
            color: c.panel,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(children: buttons),
            ),
          );
        }
        return Container(
          width: 56,
          color: c.panel,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(6),
            child: Column(children: buttons),
          ),
        );
      },
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.tool,
    required this.label,
    required this.selected,
    required this.showLabel,
    required this.onTap,
  });

  final Tool tool;
  final String label;
  final bool selected;
  final bool showLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    final color = selected ? c.accent : c.muted;
    final radius = BorderRadius.circular(10);
    return Tooltip(
      message: label,
      child: Padding(
        padding: const EdgeInsets.all(1),
        child: Material(
          color: selected ? c.accentTint : Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: SizedBox(
              width: showLabel ? 64 : 42,
              height: showLabel ? 54 : 42,
              child: showLabel
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(toolIcon(tool), size: 22, color: color),
                        const SizedBox(height: 2),
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: color),
                        ),
                      ],
                    )
                  : Icon(toolIcon(tool), size: 22, color: color),
            ),
          ),
        ),
      ),
    );
  }
}

/// Chips de captura: grade, ponto final e ortogonal.
class SnapChips extends StatelessWidget {
  const SnapChips({super.key, required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _SnapChip(label: l.snapGrid, on: controller.snapGrid, onTap: controller.toggleSnapGrid),
          const SizedBox(width: 6),
          _SnapChip(
            label: l.snapEndpoint,
            on: controller.snapEndpoint,
            onTap: controller.toggleSnapEndpoint,
          ),
          const SizedBox(width: 6),
          _SnapChip(label: l.snapOrtho, on: controller.ortho, onTap: controller.toggleOrtho),
        ],
      ),
    );
  }
}

class _SnapChip extends StatelessWidget {
  const _SnapChip({required this.label, required this.on, required this.onTap});

  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    return Material(
      color: on ? c.accentTint : c.panel,
      shape: StadiumBorder(
        side: BorderSide(color: on ? Colors.transparent : c.line, width: 0.5),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Text(label, style: TextStyle(fontSize: 11, color: on ? c.accent : c.muted)),
        ),
      ),
    );
  }
}

/// Coordenadas do cursor na unidade do desenho.
class CoordinatesLabel extends StatelessWidget {
  const CoordinatesLabel({super.key, required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final p = controller.cursor;
        final unit = controller.document.unit;
        final text = p == null
            ? '—'
            : 'X ${unit.formatNumber(p.x, locale)}  Y ${unit.formatNumber(p.y, locale)} ${unit.symbol}';
        return Text(text, style: TextStyle(fontSize: 12, color: c.muted));
      },
    );
  }
}

/// Seletor da unidade do desenho (mm, cm, m).
class UnitMenu extends StatelessWidget {
  const UnitMenu({super.key, required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => PopupMenuButton<LengthUnit>(
        tooltip: l.unitLabel,
        initialValue: controller.document.unit,
        onSelected: controller.setUnit,
        itemBuilder: (_) => [
          for (final u in LengthUnit.values) PopupMenuItem(value: u, child: Text(u.symbol)),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                controller.document.unit.symbol,
                style: TextStyle(fontSize: 12, color: c.accent, fontWeight: FontWeight.w500),
              ),
              Icon(Icons.arrow_drop_down, size: 18, color: c.accent),
            ],
          ),
        ),
      ),
    );
  }
}

/// Botões de zoom: mais, menos e ajustar à tela.
class ZoomControls extends StatelessWidget {
  const ZoomControls({super.key, required this.controller, required this.vertical});

  final EditorController controller;
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);

    Widget button(IconData icon, String tooltip, VoidCallback onTap) {
      final inner = IconButton(
        tooltip: tooltip,
        icon: Icon(icon),
        iconSize: 18,
        visualDensity: VisualDensity.compact,
        onPressed: onTap,
      );
      if (!vertical) return inner;
      return Material(
        color: c.panel,
        shape: CircleBorder(side: BorderSide(color: c.line, width: 0.5)),
        child: SizedBox(width: 38, height: 38, child: inner),
      );
    }

    final children = [
      button(Icons.add, l.zoomIn, () => controller.zoomBy(1.25)),
      button(Icons.remove, l.zoomOut, () => controller.zoomBy(0.8)),
      button(Icons.fit_screen_outlined, l.fitView, () => controller.fit(controller.viewSize)),
    ];

    return vertical
        ? Column(mainAxisSize: MainAxisSize.min, children: [
            for (final b in children) Padding(padding: const EdgeInsets.only(top: 8), child: b),
          ])
        : Row(mainAxisSize: MainAxisSize.min, children: children.reversed.toList());
  }
}

/// Barra de status do desktop: ferramenta, coordenadas, captura, unidade e zoom.
class EditorStatusBar extends StatelessWidget {
  const EditorStatusBar({super.key, required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: c.panel,
        border: Border(top: BorderSide(color: c.line, width: 0.5)),
      ),
      child: Row(
        children: [
          CoordinatesLabel(controller: controller),
          const Spacer(),
          SnapChips(controller: controller),
          const SizedBox(width: 12),
          UnitMenu(controller: controller),
          const SizedBox(width: 4),
          ZoomControls(controller: controller, vertical: false),
        ],
      ),
    );
  }
}
