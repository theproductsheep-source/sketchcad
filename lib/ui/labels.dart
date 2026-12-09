import 'package:flutter/material.dart';

import '../core/document.dart';
import '../core/geometry.dart';
import '../core/shortcuts.dart';
import '../editor/editor_controller.dart';
import '../l10n/app_localizations.dart';

String templateLabel(AppLocalizations l, TemplateKind t) => switch (t) {
      TemplateKind.blank => l.templateBlank,
      TemplateKind.plan => l.templatePlan,
      TemplateKind.part => l.templatePart,
      TemplateKind.free => l.templateFree,
    };

IconData templateIcon(TemplateKind t) => switch (t) {
      TemplateKind.blank => Icons.insert_drive_file_outlined,
      TemplateKind.plan => Icons.home_outlined,
      TemplateKind.part => Icons.settings_outlined,
      TemplateKind.free => Icons.edit_outlined,
    };

String areaLabel(AppLocalizations l, PageSize p) => switch (p) {
      PageSize.unlimited => l.areaUnlimited,
      PageSize.a4 => 'A4',
      PageSize.a3 => 'A3',
    };

String layerName(AppLocalizations l, int index) => switch (index) {
      0 => l.layerWalls,
      1 => l.layerFurniture,
      _ => l.layerDimensions,
    };

/// Nome da camada [index] do desenho: o digitado, o padrão das três
/// camadas originais ou "Camada N".
String layerDisplayName(AppLocalizations l, SketchDocument doc, int index) {
  final layer = doc.layers[index];
  final custom = layer.name;
  if (custom != null && custom.trim().isNotEmpty) return custom;
  final builtin = layer.builtin;
  if (builtin != null) return layerName(l, builtin);
  return l.layerDefaultName(index + 1);
}

String groupLabel(AppLocalizations l, ShortcutGroup g) => switch (g) {
      ShortcutGroup.tools => l.shortcutGroupTools,
      ShortcutGroup.edit => l.shortcutGroupEdit,
      ShortcutGroup.view => l.shortcutGroupView,
      ShortcutGroup.snap => l.shortcutGroupSnap,
    };

String actionLabel(AppLocalizations l, AppAction a) => switch (a) {
      AppAction.toolSelect => l.toolSelect,
      AppAction.toolLine => l.toolLine,
      AppAction.toolRect => l.toolRectangle,
      AppAction.toolCircle => l.toolCircle,
      AppAction.toolPan => l.toolPan,
      AppAction.undo => l.undo,
      AppAction.redo => l.redo,
      AppAction.deleteSelection => l.deleteSelection,
      AppAction.selectAll => l.actionSelectAll,
      AppAction.clearSelection => l.actionClearSelection,
      AppAction.zoomIn => l.zoomIn,
      AppAction.zoomOut => l.zoomOut,
      AppAction.fitView => l.fitView,
      AppAction.toggleRulers => l.actionToggleRulers,
      AppAction.toggleGrid => l.actionToggleGrid,
      AppAction.togglePoints => l.actionTogglePoints,
      AppAction.toggleOrtho => l.actionToggleOrtho,
    };

String dashLabel(AppLocalizations l, LineDash d) => switch (d) {
      LineDash.solid => l.dashSolid,
      LineDash.dashed => l.dashDashed,
      LineDash.dotted => l.dashDotted,
    };

String toolLabel(AppLocalizations l, Tool t) => switch (t) {
      Tool.select => l.toolSelect,
      Tool.line => l.toolLine,
      Tool.rect => l.toolRectangle,
      Tool.circle => l.toolCircle,
      Tool.pan => l.toolPan,
    };

IconData toolIcon(Tool t) => switch (t) {
      Tool.select => Icons.near_me_outlined,
      Tool.line => Icons.horizontal_rule,
      Tool.rect => Icons.crop_square,
      Tool.circle => Icons.circle_outlined,
      Tool.pan => Icons.pan_tool_outlined,
    };

String shapeLabel(AppLocalizations l, Shape s) => switch (s) {
      LineShape() => l.shapeLine,
      RectShape() => l.shapeRectangle,
      CircleShape() => l.shapeCircle,
    };
