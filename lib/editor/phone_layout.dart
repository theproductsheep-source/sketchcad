import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/units.dart';
import '../l10n/app_localizations.dart';
import '../ui/controls.dart';
import '../ui/sk_icons.dart';
import 'editor_controller.dart';
import 'layers.dart';
import 'properties.dart';
import 'ribbon.dart';
import 'status_bar.dart';
import 'tool_actions.dart';
import 'top_bar.dart';

/// Editor no celular. Em pé: barra no topo e, embaixo, as ferramentas e as
/// abas. Deitado: tudo isso numa coluna à esquerda. Os painéis abrem por cima
/// do desenho.
class PhoneEditor extends StatelessWidget {
  const PhoneEditor({
    super.key,
    required this.actions,
    required this.canvas,
    required this.landscape,
  });

  final EditorActions actions;
  final Widget canvas;
  final bool landscape;

  @override
  Widget build(BuildContext context) {
    final sheet = _PhoneSheet(actions: actions, landscape: landscape);
    final area = Stack(
      children: [
        Positioned.fill(child: canvas),
        Positioned(
          left: 8,
          bottom: 8,
          child: IgnorePointer(child: CoordinatesLabel(controller: actions.controller)),
        ),
        if (landscape)
          Positioned(
            top: 12,
            right: 12,
            child: FloatingCircle(
              icon: SkIcon.layers,
              tooltip: AppLocalizations.of(context)!.layers,
              onPressed: () => actions.onSheet(EditorSheet.layers),
            ),
          ),
        Positioned(
          right: 12,
          bottom: 12,
          child: _FloatingButtons(controller: actions.controller),
        ),
        if (landscape) Positioned(top: 0, right: 0, bottom: 0, child: sheet),
      ],
    );
    if (landscape) {
      return Row(
        children: [
          _SideBar(actions: actions),
          const VerticalDivider(width: 1),
          _ToolStrip(actions: actions, vertical: true),
          const VerticalDivider(width: 1),
          Expanded(child: area),
        ],
      );
    }
    return Column(
      children: [
        _PhoneTopBar(actions: actions),
        Expanded(
          // A folha cobre o desenho, as ferramentas e as abas.
          child: Stack(
            children: [
              Positioned.fill(
                child: Column(
                  children: [
                    Expanded(child: area),
                    const Divider(),
                    _ToolStrip(actions: actions, vertical: false),
                    const Divider(),
                    _BottomTabs(actions: actions),
                  ],
                ),
              ),
              Positioned(left: 0, right: 0, bottom: 0, child: sheet),
            ],
          ),
        ),
      ],
    );
  }
}

class _PhoneTopBar extends StatelessWidget {
  const _PhoneTopBar({required this.actions});

  final EditorActions actions;

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: c.panel,
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: ListenableBuilder(
        listenable: actions.changes,
        builder: (context, _) => Row(
          children: [
            const BackToHomeButton(),
            Expanded(child: DocumentName(actions: actions)),
            EditButtons(controller: actions.controller),
            SheetButton(actions: actions, sheet: EditorSheet.layers),
            FileMenuButton(actions: actions),
          ],
        ),
      ),
    );
  }
}

/// Coluna do celular deitado: voltar, abas, desfazer, refazer, excluir e "…".
class _SideBar extends StatelessWidget {
  const _SideBar({required this.actions});

  final EditorActions actions;

  @override
  Widget build(BuildContext context) => Container(
        width: 104,
        color: CadColors.of(context).panel,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: ListenableBuilder(
          listenable: actions.changes,
          builder: (context, _) => LayoutBuilder(
            // Em telas muito baixas a coluna rola em vez de cortar.
            builder: (context, box) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Center(child: BackToHomeButton()),
                        for (final tab in _tabsOf(actions))
                          EditorTabButton(actions: actions, tab: tab),
                      ],
                    ),
                    EditButtons(
                      controller: actions.controller,
                      trailing: [FileMenuButton(actions: actions)],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

List<EditorTab> _tabsOf(EditorActions actions) => [
      for (final tab in EditorTab.values)
        if (tab != EditorTab.object || actions.controller.selectionCount > 0) tab,
    ];

class _BottomTabs extends StatelessWidget {
  const _BottomTabs({required this.actions});

  final EditorActions actions;

  @override
  Widget build(BuildContext context) => Container(
        height: 56,
        color: CadColors.of(context).panel,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: ListenableBuilder(
          listenable: actions.changes,
          builder: (context, _) => Row(
            children: [
              for (final tab in _tabsOf(actions))
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1),
                    child: SkToggle(
                      label: tabLabel(AppLocalizations.of(context)!, tab, actions.controller),
                      selected: actions.tabs.tab == tab,
                      solid: tab == EditorTab.object,
                      style: SkText.tab,
                      padding: 2,
                      onTap: () => actions.tabs.open(tab),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
}

/// As ferramentas da aba aberta, numa linha (em pé) ou coluna (deitado).
class _ToolStrip extends StatelessWidget {
  const _ToolStrip({required this.actions, required this.vertical});

  final EditorActions actions;
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: vertical ? 60 : null,
      height: vertical ? null : 64,
      color: CadColors.of(context).panel,
      child: ListenableBuilder(
        listenable: actions.changes,
        builder: (context, _) {
          final l = AppLocalizations.of(context)!;
          final tab = actions.tabs.tab;
          final tools = [
            if (tab == EditorTab.object)
              ToolAction(
                icon: SkIcon.properties,
                label: l.properties,
                selected: actions.sheet == EditorSheet.properties,
                onTap: () => actions.onSheet(EditorSheet.properties),
              ),
            for (final group in toolGroups(context, actions.controller, tab)) ...group.actions,
          ];
          return ListView.separated(
            key: ValueKey(tab),
            scrollDirection: vertical ? Axis.vertical : Axis.horizontal,
            padding: vertical
                ? const EdgeInsets.symmetric(vertical: 4, horizontal: 6)
                : const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            itemCount: tools.length,
            separatorBuilder: (_, __) => const SizedBox.square(dimension: 2),
            itemBuilder: (_, i) => PhoneToolButton(action: tools[i], showLabel: !vertical),
          );
        },
      ),
    );
  }
}

/// Botão redondo sobre o desenho.
class FloatingCircle extends StatelessWidget {
  const FloatingCircle({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.selected = false,
  });

  final SkIcon icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    return DecoratedBox(
      decoration: const BoxDecoration(shape: BoxShape.circle, boxShadow: surfaceShadow),
      child: Material(
        color: c.panel,
        shape: CircleBorder(side: BorderSide(color: selected ? c.accent : c.line)),
        clipBehavior: Clip.antiAlias,
        child: SkIconButton(icon: icon, tooltip: tooltip, onPressed: onPressed),
      ),
    );
  }
}

/// Precisão (captura e unidade) e linha de comando.
class _FloatingButtons extends StatefulWidget {
  const _FloatingButtons({required this.controller});

  final EditorController controller;

  @override
  State<_FloatingButtons> createState() => _FloatingButtonsState();
}

class _FloatingButtonsState extends State<_FloatingButtons> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = widget.controller;
    final wide = MediaQuery.orientationOf(context) == Orientation.landscape;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        // Com a linha de comando aberta, o teclado já ocupa este canto.
        if (c.commandBarOpen) return const SizedBox.shrink();
        final card = TapRegion(
          groupId: this,
          onTapOutside: (_) => setState(() => _open = false),
          child: SizedBox(
            width: 224,
            child: SkCard(
              padding: const EdgeInsets.all(12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SkSwitchRow(label: l.snapGrid, value: c.snapGrid, onTap: c.toggleSnapGrid),
                  SkSwitchRow(label: l.snap, value: c.snapPointsOn, onTap: c.toggleSnapPoints),
                  SkSwitchRow(label: l.snapOrtho, value: c.ortho, onTap: c.toggleOrtho),
                  const SizedBox(height: 8),
                  SkSegmented<LengthUnit>(
                    value: c.document.unit,
                    options: {for (final u in LengthUnit.values) u: u.symbol},
                    onChanged: c.setUnit,
                  ),
                ],
              ),
            ),
          ),
        );
        final buttons = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TapRegion(
              groupId: this,
              child: FloatingCircle(
                icon: SkIcon.snapOptions,
                tooltip: l.precision,
                selected: _open,
                onPressed: () => setState(() => _open = !_open),
              ),
            ),
            const SizedBox(height: 8),
            FloatingCircle(
              icon: SkIcon.command,
              tooltip: l.commandsOpen,
              onPressed: () {
                setState(() => _open = false);
                c.openCommandBar();
              },
            ),
          ],
        );
        return wide
            ? Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (_open) ...[card, const SizedBox(width: 8)],
                  buttons,
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (_open) ...[card, const SizedBox(height: 8)],
                  buttons,
                ],
              );
      },
    );
  }
}

class _PhoneSheet extends StatelessWidget {
  const _PhoneSheet({required this.actions, required this.landscape});

  final EditorActions actions;
  final bool landscape;

  @override
  Widget build(BuildContext context) {
    final sheet = actions.sheet;
    if (sheet == null) return const SizedBox.shrink();
    final content = sheetContent(actions, sheet);
    if (landscape) return SizedBox(width: 296, child: SidePanelSurface(child: content));
    return BottomSheetSurface(maxHeightFactor: 0.55, child: content);
  }
}

/// Conteúdo do painel [sheet].
Widget sheetContent(EditorActions actions, EditorSheet sheet, {bool twoColumns = false}) {
  void close() => actions.onSheet(sheet);
  return switch (sheet) {
    EditorSheet.layers => LayersSheet(controller: actions.controller, onClose: close),
    EditorSheet.properties => PropertiesSheet(
        controller: actions.controller,
        onClose: close,
        twoColumns: twoColumns,
      ),
  };
}

/// Fundo de um painel ao lado do desenho.
class SidePanelSurface extends StatelessWidget {
  const SidePanelSurface({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    return Material(
      color: c.panel,
      shape: Border.symmetric(vertical: BorderSide(color: c.line)),
      child: Align(alignment: Alignment.topCenter, child: child),
    );
  }
}

/// Fundo de uma folha que sobe da base da tela.
class BottomSheetSurface extends StatelessWidget {
  const BottomSheetSurface({super.key, required this.child, required this.maxHeightFactor});

  final Widget child;

  /// Altura máxima, como parte da altura da tela.
  final double maxHeightFactor;

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    const radius = BorderRadius.vertical(top: Radius.circular(12));
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * maxHeightFactor,
      ),
      child: DecoratedBox(
        decoration: const BoxDecoration(borderRadius: radius, boxShadow: surfaceShadow),
        child: Material(
          color: c.panel,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(color: c.line),
          ),
          child: Padding(padding: const EdgeInsets.only(top: 4), child: child),
        ),
      ),
    );
  }
}
