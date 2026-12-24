import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/units.dart';
import '../l10n/app_localizations.dart';
import '../ui/dialogs.dart';
import '../ui/labels.dart';
import '../core/settings.dart';
import '../app.dart';
import 'document_files.dart';
import 'editor_controller.dart';
import '../ui/sk_icons.dart';
import '../ui/adaptive.dart';

/// Barra superior do editor: voltar, nome, desfazer/refazer, excluir, painel e
/// ajustes. No celular, os ajustes ficam no menu Arquivo.
class EditorTopBar extends StatelessWidget {
  const EditorTopBar({
    super.key,
    required this.controller,
    required this.showPanelButton,
    this.onPanel,
    this.files,
    this.onExport,
  });

  final EditorController controller;
  final bool showPanelButton;
  final VoidCallback? onPanel;

  /// Salvar/abrir arquivos; nulo desliga o menu Arquivo.
  final DocumentFiles? files;
  final VoidCallback? onExport;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    final m = UiMetrics.of(context);
    final settingsInMenu = showPanelButton && files != null;
    return IconButtonTheme(
      data: IconButtonThemeData(style: IconButton.styleFrom(iconSize: m.barIcon)),
      child: Container(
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
                    [
                      toolLabel(l, controller.tool),
                      controller.document.unit.symbol,
                      if (files?.fileName case final name?) name,
                      if (files?.unsavedToFile ?? false) '●',
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: c.muted),
                  ),
                ],
              ),
            ),
            if (files case final files?)
              _FileMenu(files: files, onExport: onExport, showSettings: settingsInMenu),
            IconButton(
              tooltip: l.commandBarTooltip,
              icon: const SkIconView(SkIcon.command),
              onPressed: controller.openCommandBar,
            ),
            IconButton(
              tooltip: l.undo,
              icon: const SkIconView(SkIcon.undo),
              onPressed: controller.canUndo ? controller.undo : null,
            ),
            IconButton(
              tooltip: l.redo,
              icon: const SkIconView(SkIcon.redo),
              onPressed: controller.canRedo ? controller.redo : null,
            ),
            IconButton(
              tooltip: l.deleteSelection,
              icon: const SkIconView(SkIcon.delete),
              onPressed: controller.selectedShapes.isEmpty ? null : controller.deleteSelected,
            ),
            if (showPanelButton)
              IconButton(
                tooltip: l.panel,
                icon: const Icon(Icons.view_sidebar_outlined),
                onPressed: onPanel,
              ),
            if (!settingsInMenu)
              IconButton(
                tooltip: l.settings,
                icon: const SkIconView(SkIcon.settings),
                onPressed: () => showSettingsDialog(context),
              ),
          ],
        ),
      ),
    ));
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
          width: UiMetrics.of(context).toolButton + 14,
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
    final m = UiMetrics.of(context);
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
              width: showLabel ? 64 : m.toolButton,
              height: showLabel ? 54 : m.toolButton,
              child: showLabel
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _toolGlyph(tool, color, m.toolIcon),
                        const SizedBox(height: 2),
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: color),
                        ),
                      ],
                    )
                  : _toolGlyph(tool, color, m.toolIcon),
            ),
          ),
        ),
      ),
    );
  }
}

Widget _toolGlyph(Tool tool, Color color, double size) =>
    SkIconView(toolIcon(tool), size: size, color: color);

/// Chips de captura (um por tipo de ponto, grade e ortogonal) e o botão das
/// opções de snap.
class SnapChips extends StatelessWidget {
  const SnapChips({super.key, required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _SnapChip(label: l.snapGrid, on: controller.snapGrid, onTap: controller.toggleSnapGrid),
          const SizedBox(width: 6),
          _SnapChip(
            label: l.snapChipEndpoint,
            on: controller.snapEndpoint,
            onTap: controller.toggleSnapEndpoint,
          ),
          const SizedBox(width: 6),
          _SnapChip(
            label: l.snapChipMidpoint,
            on: controller.snapMidpoint,
            onTap: controller.toggleSnapMidpoint,
          ),
          const SizedBox(width: 6),
          _SnapChip(
            label: l.snapChipCenter,
            on: controller.snapCenter,
            onTap: controller.toggleSnapCenter,
          ),
          const SizedBox(width: 6),
          _SnapChip(
            label: l.snapChipIntersection,
            on: controller.snapIntersection,
            onTap: controller.toggleSnapIntersection,
          ),
          const SizedBox(width: 6),
          _SnapChip(label: l.snapOrtho, on: controller.ortho, onTap: controller.toggleOrtho),
          IconButton(
            tooltip: l.snapOptions,
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            color: c.muted,
            icon: const Icon(Icons.tune),
            onPressed: () => showSnapOptionsDialog(context, controller),
          ),
        ],
      ),
    );
  }
}

/// Opções de captura: tipos de ponto, distância, espaçamento da grade e réguas.
Future<void> showSnapOptionsDialog(BuildContext context, EditorController controller) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final l = AppLocalizations.of(dialogContext)!;
      final locale = Localizations.localeOf(dialogContext).toLanguageTag();
      return AlertDialog(
        title: Text(l.snapOptions),
        content: SizedBox(
          width: 360,
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              Widget toggle(String label, bool value, VoidCallback onTap, {IconData? icon}) =>
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(label),
                    value: value,
                    onChanged: (_) => onTap(),
                  );

              Widget section(String label) => Padding(
                    padding: const EdgeInsets.only(top: 12, bottom: 6),
                    child: Text(
                      label,
                      style: TextStyle(fontSize: 12, color: CadColors.of(context).muted),
                    ),
                  );

              final unit = controller.document.unit;
              return SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    toggle(l.snapGrid, controller.snapGrid, controller.toggleSnapGrid),
                    toggle(l.snapEndpoint, controller.snapEndpoint, controller.toggleSnapEndpoint),
                    toggle(l.snapMidpoint, controller.snapMidpoint, controller.toggleSnapMidpoint),
                    toggle(l.snapCenter, controller.snapCenter, controller.toggleSnapCenter),
                    toggle(
                      l.snapIntersection,
                      controller.snapIntersection,
                      controller.toggleSnapIntersection,
                    ),
                    toggle(l.snapOrtho, controller.ortho, controller.toggleOrtho),
                    section(l.snapDistance),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<double>(
                        showSelectedIcon: false,
                        segments: [
                          for (final r in EditorController.snapRadii)
                            ButtonSegment(value: r, label: Text('${r.round()} px')),
                        ],
                        selected: {controller.snapRadiusPx},
                        onSelectionChanged: (s) => controller.setSnapRadius(s.first),
                      ),
                    ),
                    section(l.gridSpacing),
                    DropdownButton<double>(
                      isExpanded: true,
                      value: controller.customGridMm ?? 0,
                      items: [
                        DropdownMenuItem(value: 0, child: Text(l.gridAuto)),
                        for (final step in EditorController.gridSteps)
                          DropdownMenuItem(value: step, child: Text(unit.format(step, locale))),
                      ],
                      onChanged: (v) {
                        if (v != null) controller.setGridStep(v == 0 ? null : v);
                      },
                    ),
                    const SizedBox(height: 4),
                    toggle(l.showRulers, controller.showRulers, controller.toggleRulers),
                  ],
                ),
              );
            },
          ),
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(dialogContext), child: Text(l.done)),
        ],
      );
    },
  );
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

    Widget button(Widget icon, String tooltip, VoidCallback onTap) {
      final inner = IconButton(
        tooltip: tooltip,
        icon: icon,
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
      button(const Icon(Icons.add), l.zoomIn, () => controller.zoomBy(1.25)),
      button(const Icon(Icons.remove), l.zoomOut, () => controller.zoomBy(0.8)),
      button(const SkIconView(SkIcon.fit), l.fitView, () => controller.fit(controller.viewSize)),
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
          const SizedBox(width: 12),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                reverse: true,
                child: SnapChips(controller: controller),
              ),
            ),
          ),
          const SizedBox(width: 12),
          UnitMenu(controller: controller),
          const SizedBox(width: 4),
          _RulersButton(controller: controller),
          ZoomControls(controller: controller, vertical: false),
        ],
      ),
    );
  }
}

/// Liga ou desliga as réguas.
class _RulersButton extends StatelessWidget {
  const _RulersButton({required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => IconButton(
        tooltip: l.rulers,
        iconSize: 18,
        visualDensity: VisualDensity.compact,
        color: controller.showRulers ? c.accent : c.muted,
        icon: const SkIconView(SkIcon.ruler),
        onPressed: controller.toggleRulers,
      ),
    );
  }
}


/// Menu "Arquivo": salvar, salvar como, exportar e salvamento automático.
/// Em telas largas aparece com texto; nas estreitas, só o ícone. Com
/// [showSettings], também abre as configurações.
class _FileMenu extends StatelessWidget {
  const _FileMenu({required this.files, this.onExport, this.showSettings = false});

  final DocumentFiles files;
  final VoidCallback? onExport;
  final bool showSettings;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final SettingsController settings = AppScope.of(context).settings;
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final m = UiMetrics.of(context);

    PopupMenuItem<String> item(String value, SkIcon icon, String label, [String? hint]) =>
        PopupMenuItem(
          value: value,
          child: Row(
            children: [
              SkIconView(icon, size: 18),
              const SizedBox(width: 10),
              Expanded(child: Text(label)),
              if (hint != null && wide)
                Padding(
                  padding: const EdgeInsets.only(left: 16),
                  child: Text(hint, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                ),
            ],
          ),
        );

    return ListenableBuilder(
      listenable: Listenable.merge([files, settings]),
      builder: (context, _) => PopupMenuButton<String>(
        tooltip: l.menuFile,
        onSelected: (v) {
          switch (v) {
            case 'save':
              files.save();
            case 'saveAs':
              files.saveAs();
            case 'export':
              onExport?.call();
            case 'autosave':
              settings.setAutosave(!settings.autosave);
            case 'settings':
              showSettingsDialog(context);
          }
        },
        itemBuilder: (_) => [
          item('save', SkIcon.save, l.save, 'Ctrl+S'),
          item('saveAs', SkIcon.saveas, l.saveAs, 'Ctrl+Shift+S'),
          item('export', SkIcon.exportFile, l.exportMenu, 'Ctrl+E'),
          const PopupMenuDivider(),
          CheckedPopupMenuItem(
            value: 'autosave',
            checked: settings.autosave,
            child: Text(l.fileAutosave),
          ),
          if (showSettings) ...[
            const PopupMenuDivider(),
            item('settings', SkIcon.settings, l.settings),
          ],
        ],
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: wide ? 10 : 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SkIconView(SkIcon.save, size: m.barIcon),
              if (wide) ...[
                const SizedBox(width: 6),
                Text(l.menuFile, style: const TextStyle(fontSize: 13)),
                const Icon(Icons.arrow_drop_down, size: 18),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
