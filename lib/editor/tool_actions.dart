import 'package:flutter/material.dart';

import '../core/geometry.dart';
import '../core/perspective.dart';
import '../core/shortcuts.dart';
import '../l10n/app_localizations.dart';
import '../ui/controls.dart';
import '../ui/labels.dart';
import '../ui/sk_icons.dart';
import 'editor_controller.dart';
import 'properties.dart' show selectionTitle;
import 'snap_options.dart';

/// Abas da faixa de ferramentas. [object] só existe com algo selecionado.
enum EditorTab { draw, modify, annotate, view, object }

/// Aba aberta. Ao selecionar um objeto com a ferramenta Seleção, a aba dele
/// abre sozinha; ao soltar a seleção, volta a que estava antes.
class EditorTabs extends ChangeNotifier {
  EditorTabs(this._controller) {
    _hadSelection = _controller.selectionCount > 0;
    _controller.addListener(_onController);
  }

  final EditorController _controller;
  EditorTab _tab = EditorTab.draw;
  EditorTab _previous = EditorTab.draw;
  bool _hadSelection = false;

  EditorTab get tab => _tab;

  void open(EditorTab tab) {
    if (tab == _tab) return;
    if (tab == EditorTab.object) _previous = _tab;
    _tab = tab;
    notifyListeners();
  }

  void _onController() {
    final has = _controller.selectionCount > 0;
    if (has == _hadSelection) return;
    _hadSelection = has;
    if (has && _controller.tool == Tool.select) {
      open(EditorTab.object);
    } else if (!has && _tab == EditorTab.object) {
      open(_previous);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onController);
    super.dispose();
  }
}

String tabLabel(AppLocalizations l, EditorTab tab, EditorController c) => switch (tab) {
      EditorTab.draw => l.tabDraw,
      EditorTab.modify => l.tabModify,
      EditorTab.annotate => l.tabAnnotate,
      EditorTab.view => l.tabView,
      EditorTab.object => selectionTitle(l, c),
    };

/// Um botão da faixa de ferramentas. Com [menu], o toque abre as opções.
class ToolAction {
  const ToolAction({
    required this.icon,
    required this.label,
    this.onTap,
    this.menu,
    this.selected = false,
    this.shortcut,
  });

  final SkIcon icon;
  final String label;

  /// Nulo (e sem [menu]) desliga o botão. Com [menu], é o que o item faz dentro
  /// do botão Mais, que não abre outro menu.
  final VoidCallback? onTap;
  final List<SkMenuItem<VoidCallback>>? menu;
  final bool selected;

  /// Ação que faz o mesmo pelo teclado: o atalho dela aparece na dica.
  final AppAction? shortcut;

  bool get enabled => onTap != null || menu != null;

  Future<void> run(BuildContext context, {bool above = false}) async {
    final items = menu;
    if (items == null) {
      onTap?.call();
      return;
    }
    (await showSkMenu<VoidCallback>(context, items, above: above))?.call();
  }
}

/// Botões que fazem parte de um mesmo assunto, com o nome embaixo.
class ToolGroup {
  const ToolGroup(this.label, this.actions);

  final String label;
  final List<ToolAction> actions;
}

SkIcon dimKindIcon(DimKind kind) => switch (kind) {
      DimKind.aligned => SkIcon.dimAligned,
      DimKind.horizontal => SkIcon.dimH,
      DimKind.vertical => SkIcon.dimV,
      DimKind.radius => SkIcon.dimRadius,
      DimKind.diameter => SkIcon.dimDiameter,
      DimKind.angular => SkIcon.dimAngular,
    };

/// Ação do teclado que escolhe o tipo de cota [kind].
AppAction dimShortcut(DimKind kind) => switch (kind) {
      DimKind.aligned => AppAction.dimAligned,
      DimKind.horizontal => AppAction.dimHorizontal,
      DimKind.vertical => AppAction.dimVertical,
      DimKind.radius => AppAction.dimRadius,
      DimKind.diameter => AppAction.dimDiameter,
      DimKind.angular => AppAction.dimAngular,
    };

/// Ação do teclado que ativa a ferramenta [t].
AppAction toolShortcut(Tool t) => switch (t) {
      Tool.select => AppAction.toolSelect,
      Tool.line => AppAction.toolLine,
      Tool.rect => AppAction.toolRect,
      Tool.circle => AppAction.toolCircle,
      Tool.arc => AppAction.toolArc,
      Tool.polyline => AppAction.toolPolyline,
      Tool.brush => AppAction.toolBrush,
      Tool.perspective => AppAction.toolPerspective,
      Tool.offset => AppAction.toolOffset,
      Tool.dim => AppAction.toolDimension,
      Tool.pan => AppAction.toolPan,
      Tool.move => AppAction.toolMove,
      Tool.copy => AppAction.toolCopy,
      Tool.rotate => AppAction.toolRotate,
      Tool.mirror => AppAction.toolMirror,
      Tool.scale => AppAction.toolScale,
      Tool.paste => AppAction.paste,
    };

/// Os botões da aba [tab]. É a mesma lista para o computador, o tablet e o
/// celular; [panels] inclui os botões dos painéis fixos do computador.
List<ToolGroup> toolGroups(
  BuildContext context,
  EditorController c,
  EditorTab tab, {
  bool panels = false,
}) {
  final l = AppLocalizations.of(context)!;

  ToolAction tool(Tool t, {String? label}) => ToolAction(
        icon: toolIcon(t),
        label: label ?? toolLabel(l, t),
        selected: c.tool == t,
        onTap: () => c.setTool(t),
        shortcut: toolShortcut(t),
      );

  final offset = ToolAction(
    icon: SkIcon.offset,
    label: l.toolOffset,
    selected: c.tool == Tool.offset,
    onTap: c.startOffset,
    shortcut: AppAction.toolOffset,
  );
  final delete = ToolAction(
    icon: SkIcon.delete,
    label: l.delete,
    onTap: c.selectionCount == 0 ? null : c.deleteSelected,
    shortcut: AppAction.deleteSelection,
  );
  final transform = ToolGroup(l.groupTransform, [
    tool(Tool.move),
    tool(Tool.copy),
    tool(Tool.rotate),
    tool(Tool.mirror),
    tool(Tool.scale),
  ]);
  final hasSelection = c.selectionCount > 0;
  final clipboard = ToolGroup(l.groupClipboard, [
    ToolAction(
      icon: SkIcon.clipboardCopy,
      label: l.actionCopyClipboard,
      onTap: hasSelection ? c.copySelection : null,
      shortcut: AppAction.copyClipboard,
    ),
    ToolAction(
      icon: SkIcon.paste,
      label: l.actionPaste,
      selected: c.tool == Tool.paste,
      onTap: c.clipboardCount > 0 ? c.startPaste : null,
      shortcut: AppAction.paste,
    ),
    ToolAction(
      icon: SkIcon.duplicate,
      label: l.actionDuplicate,
      onTap: hasSelection ? c.duplicateSelection : null,
      shortcut: AppAction.duplicate,
    ),
  ]);
  final isPolyline = c.selected is PolylineShape;
  final vertices = ToolGroup(l.propVertices, [
    ToolAction(
      icon: SkIcon.vertexAdd,
      label: l.vertexAdd,
      onTap: isPolyline ? c.insertVertex : null,
      shortcut: AppAction.vertexInsert,
    ),
    ToolAction(
      icon: SkIcon.vertexRemove,
      label: l.vertexRemove,
      onTap: c.canRemoveVertex ? c.removeVertex : null,
      shortcut: AppAction.vertexRemove,
    ),
  ]);
  final perspective = c.perspective;
  final perspectiveOn = perspective?.visible ?? false;

  void openPerspective(PerspectiveMode mode) {
    c.showPerspective();
    c.setPerspectiveMode(mode);
    c.setTool(Tool.perspective);
  }

  switch (tab) {
    case EditorTab.draw:
      return [
        ToolGroup(l.groupNavigate, [tool(Tool.select, label: l.selectTool), tool(Tool.pan)]),
        ToolGroup(l.groupShapes, [
          tool(Tool.line),
          tool(Tool.polyline),
          tool(Tool.rect),
          tool(Tool.circle),
          ToolAction(
            icon: SkIcon.arc,
            label: l.toolArc,
            selected: c.tool == Tool.arc,
            shortcut: AppAction.toolArc,
            menu: [
              for (final center in [false, true])
                SkMenuItem(
                  () {
                    c.setTool(Tool.arc);
                    c.setArcByCenter(center);
                  },
                  center ? l.arcModeCenter : l.arcMode3pt,
                  icon: center ? SkIcon.arcCenter : SkIcon.arc3p,
                  checked: c.tool == Tool.arc && c.arcByCenter == center,
                ),
            ],
          ),
        ]),
        ToolGroup(l.groupFree, [tool(Tool.brush)]),
        ToolGroup(l.groupGuide, [
          ToolAction(
            icon: SkIcon.perspective,
            label: l.toolPerspective,
            selected: c.tool == Tool.perspective,
            shortcut: AppAction.toolPerspective,
            onTap: () => c.setTool(Tool.perspective),
            menu: [
              for (final mode in PerspectiveMode.values)
                SkMenuItem(
                  () => openPerspective(mode),
                  mode == PerspectiveMode.onePoint ? l.perspMode1 : l.perspMode2,
                  icon: mode == PerspectiveMode.onePoint ? SkIcon.persp1 : SkIcon.persp2,
                  checked: perspectiveOn && perspective?.mode == mode,
                ),
              if (perspectiveOn)
                SkMenuItem(c.hidePerspective, l.perspHide, icon: SkIcon.layerHide),
            ],
          ),
        ]),
        ToolGroup(l.groupQuickModify, [offset]),
        ToolGroup(l.groupMeasure, [tool(Tool.dim)]),
      ];
    case EditorTab.modify:
      return [
        transform,
        ToolGroup(l.groupAdjust, [offset]),
        clipboard,
        vertices,
        ToolGroup(l.delete, [delete]),
      ];
    case EditorTab.annotate:
      return [
        ToolGroup(l.cmdGroupDimension, [
          for (final kind in DimKind.values)
            ToolAction(
              icon: dimKindIcon(kind),
              label: dimKindLabel(l, kind),
              selected: c.tool == Tool.dim && c.dimKind == kind,
              onTap: () => c.setDimKind(kind),
              shortcut: dimShortcut(kind),
            ),
        ]),
        ToolGroup(l.shortcutGroupSnap, [
          for (final s in snapKinds(l, c))
            ToolAction(
              icon: s.icon,
              label: s.label,
              selected: s.on,
              onTap: s.toggle,
              shortcut: s.shortcut,
            ),
        ]),
      ];
    case EditorTab.view:
      return [
        ToolGroup(l.groupZoom, [
          ToolAction(
            icon: SkIcon.zoomIn,
            label: l.zoomIn,
            onTap: () => c.zoomBy(1.25),
            shortcut: AppAction.zoomIn,
          ),
          ToolAction(
            icon: SkIcon.zoomOut,
            label: l.zoomOut,
            onTap: () => c.zoomBy(0.8),
            shortcut: AppAction.zoomOut,
          ),
          ToolAction(
            icon: SkIcon.fit,
            label: l.fitView,
            onTap: () => c.fit(c.viewSize),
            shortcut: AppAction.fitView,
          ),
        ]),
        ToolGroup(l.groupShow, [
          ToolAction(
            icon: SkIcon.ruler,
            label: l.rulers,
            selected: c.showRulers,
            onTap: c.toggleRulers,
            shortcut: AppAction.toggleRulers,
          ),
          ToolAction(
            icon: SkIcon.snapGrid,
            label: l.showGrid,
            selected: c.showGrid,
            onTap: c.toggleShowGrid,
            shortcut: AppAction.toggleShowGrid,
          ),
          ToolAction(
            icon: SkIcon.perspective,
            label: l.toolPerspective,
            selected: perspectiveOn,
            onTap: c.togglePerspective,
            shortcut: AppAction.togglePerspective,
          ),
          if (panels) ...[
            ToolAction(
              icon: SkIcon.panelLeft,
              label: l.leftPanel,
              selected: c.showLeftPanel,
              onTap: c.toggleLeftPanel,
              shortcut: AppAction.toggleLeftPanel,
            ),
            ToolAction(
              icon: SkIcon.panelRight,
              label: l.rightPanel,
              selected: c.showRightPanel,
              onTap: c.toggleRightPanel,
              shortcut: AppAction.toggleRightPanel,
            ),
          ],
        ]),
        ToolGroup(l.shortcutGroupSnap, [
          ToolAction(
            icon: SkIcon.snapOptions,
            label: l.snapOptions,
            onTap: () => showSnapOptionsDialog(context, c),
            shortcut: AppAction.snapOptions,
          ),
        ]),
      ];
    case EditorTab.object:
      return [
        transform,
        ToolGroup(l.groupAdjust, [offset]),
        clipboard,
        if (isPolyline) vertices,
        ToolGroup(l.delete, [delete]),
      ];
  }
}
