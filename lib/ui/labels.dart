import 'package:intl/intl.dart' show DateFormat;

import '../core/commands.dart';
import '../core/document.dart';
import '../core/geometry.dart';
import '../core/offset.dart';
import '../core/shortcuts.dart';
import '../editor/editor_controller.dart';
import '../l10n/app_localizations.dart';
import 'sk_icons.dart';

String templateLabel(AppLocalizations l, TemplateKind t) => switch (t) {
      TemplateKind.blank => l.templateBlank,
      TemplateKind.plan => l.templatePlan,
      TemplateKind.part => l.templatePart,
      TemplateKind.free => l.templateFree,
    };

SkIcon templateIcon(TemplateKind t) => switch (t) {
      TemplateKind.blank => SkIcon.templateBlank,
      TemplateKind.plan => SkIcon.templatePlan,
      TemplateKind.part => SkIcon.templatePart,
      TemplateKind.free => SkIcon.templateFree,
    };

/// Quando o desenho mudou: "Hoje, 14:20", "Ontem, 09:05" ou "18 dez, 16:42".
String modifiedLabel(AppLocalizations l, DateTime when, String locale, {DateTime? now}) {
  final today = now ?? DateTime.now();
  final time = DateFormat.Hm(locale).format(when);
  final days = DateTime.utc(today.year, today.month, today.day)
      .difference(DateTime.utc(when.year, when.month, when.day))
      .inDays;
  if (days == 0) return l.todayAt(time);
  if (days == 1) return l.yesterdayAt(time);
  // Em inglês o mês vem antes; em pt e es, sem o "de" e sem o ponto.
  final year = days.abs() < 300 ? '' : ' y';
  final pattern = locale.startsWith('en') ? 'MMM d$year' : 'd MMM$year';
  return '${DateFormat(pattern, locale).format(when).replaceAll('.', '')}, $time';
}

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
      ShortcutGroup.file => l.shortcutGroupFile,
      ShortcutGroup.tools => l.shortcutGroupTools,
      ShortcutGroup.edit => l.shortcutGroupEdit,
      ShortcutGroup.view => l.shortcutGroupView,
      ShortcutGroup.snap => l.shortcutGroupSnap,
    };

String actionLabel(AppLocalizations l, AppAction a) => switch (a) {
      AppAction.save => l.save,
      AppAction.saveAs => l.saveAs,
      AppAction.exportFile => l.exportMenu,
      AppAction.toolSelect => l.toolSelect,
      AppAction.toolLine => l.toolLine,
      AppAction.toolRect => l.toolRectangle,
      AppAction.toolCircle => l.toolCircle,
      AppAction.toolArc => l.toolArc,
      AppAction.toolPolyline => l.toolPolyline,
      AppAction.toolBrush => l.toolBrush,
      AppAction.toolPerspective => l.toolPerspective,
      AppAction.toolOffset => l.toolOffset,
      AppAction.toolDimension => l.toolDimension,
      AppAction.toolPan => l.toolPan,
      AppAction.toolMove => l.toolMove,
      AppAction.toolCopy => l.toolCopy,
      AppAction.toolRotate => l.toolRotate,
      AppAction.toolMirror => l.toolMirror,
      AppAction.toolScale => l.toolScale,
      AppAction.undo => l.undo,
      AppAction.redo => l.redo,
      AppAction.deleteSelection => l.deleteSelection,
      AppAction.selectAll => l.actionSelectAll,
      AppAction.clearSelection => l.actionClearSelection,
      AppAction.copyClipboard => l.actionCopyClipboard,
      AppAction.paste => l.actionPaste,
      AppAction.duplicate => l.actionDuplicate,
      AppAction.zoomIn => l.zoomIn,
      AppAction.zoomOut => l.zoomOut,
      AppAction.fitView => l.fitView,
      AppAction.toggleRulers => l.actionToggleRulers,
      AppAction.toggleGrid => l.actionToggleGrid,
      AppAction.togglePoints => l.actionTogglePoints,
      AppAction.toggleOrtho => l.actionToggleOrtho,
      AppAction.dimAligned => l.cmdDescDim,
      AppAction.dimHorizontal => l.cmdDescDimH,
      AppAction.dimVertical => l.cmdDescDimV,
      AppAction.dimRadius => l.cmdDescDimR,
      AppAction.dimDiameter => l.cmdDescDimD,
      AppAction.dimAngular => l.cmdDescDimA,
      AppAction.vertexInsert => l.vertexAdd,
      AppAction.vertexRemove => l.vertexRemove,
      AppAction.toggleShowGrid => l.actionToggleShowGrid,
      AppAction.togglePerspective => l.actionTogglePerspective,
      AppAction.toggleLeftPanel => l.leftPanel,
      AppAction.toggleRightPanel => l.rightPanel,
      AppAction.toggleEndpoint => l.cmdDescEndpoint,
      AppAction.toggleMidpoint => l.cmdDescMidpoint,
      AppAction.toggleCenter => l.cmdDescCenter,
      AppAction.toggleIntersection => l.cmdDescIntersection,
      AppAction.snapOptions => l.snapOptions,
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
      Tool.arc => l.toolArc,
      Tool.polyline => l.toolPolyline,
      Tool.brush => l.toolBrush,
      Tool.perspective => l.toolPerspective,
      Tool.offset => l.toolOffset,
      Tool.dim => l.toolDimension,
      Tool.pan => l.toolPan,
      Tool.move => l.toolMove,
      Tool.copy => l.toolCopy,
      Tool.rotate => l.toolRotate,
      Tool.mirror => l.toolMirror,
      Tool.scale => l.toolScale,
      Tool.paste => l.actionPaste,
    };

SkIcon toolIcon(Tool t) => switch (t) {
      Tool.select => SkIcon.select,
      Tool.line => SkIcon.line,
      Tool.rect => SkIcon.rect,
      Tool.circle => SkIcon.circle,
      Tool.arc => SkIcon.arc,
      Tool.polyline => SkIcon.polyline,
      Tool.brush => SkIcon.brush,
      Tool.perspective => SkIcon.perspective,
      Tool.offset => SkIcon.offset,
      Tool.dim => SkIcon.dimension,
      Tool.pan => SkIcon.pan,
      Tool.move => SkIcon.move,
      Tool.copy => SkIcon.copy,
      Tool.rotate => SkIcon.rotate,
      Tool.mirror => SkIcon.mirror,
      Tool.scale => SkIcon.scale,
      Tool.paste => SkIcon.paste,
    };

String shapeLabel(AppLocalizations l, Shape s) => switch (s) {
      LineShape() => l.shapeLine,
      RectShape() => l.shapeRectangle,
      CircleShape() => l.shapeCircle,
      ArcShape() => l.shapeArc,
      PolylineShape() => l.shapePolyline,
      FreehandShape() => l.shapeFreehand,
      DimensionShape() => l.shapeDimension,
    };

String dimKindLabel(AppLocalizations l, DimKind k) => switch (k) {
      DimKind.aligned => l.dimAligned,
      DimKind.horizontal => l.dimHorizontal,
      DimKind.vertical => l.dimVertical,
      DimKind.radius => l.dimRadius,
      DimKind.diameter => l.dimDiameter,
      DimKind.angular => l.dimAngular,
    };

String commandGroupLabel(AppLocalizations l, CommandGroup g) => switch (g) {
      CommandGroup.file => l.cmdGroupFile,
      CommandGroup.tools => l.cmdGroupTools,
      CommandGroup.draw => l.cmdGroupDraw,
      CommandGroup.modify => l.cmdGroupModify,
      CommandGroup.dimension => l.cmdGroupDimension,
      CommandGroup.view => l.cmdGroupView,
      CommandGroup.snap => l.cmdGroupSnap,
    };

String commandDescription(AppLocalizations l, CommandId id) => switch (id) {
      CommandId.save => l.cmdDescSave,
      CommandId.saveAs => l.cmdDescSaveAs,
      CommandId.export => l.cmdDescExport,
      CommandId.autosave => l.cmdDescAutosave,
      CommandId.select => l.cmdDescSelect,
      CommandId.pan => l.cmdDescPan,
      CommandId.line => l.cmdDescLine,
      CommandId.rect => l.cmdDescRect,
      CommandId.circle => l.cmdDescCircle,
      CommandId.arc => l.cmdDescArc,
      CommandId.polyline => l.cmdDescPolyline,
      CommandId.brush => l.cmdDescBrush,
      CommandId.perspective => l.cmdDescPerspective,
      CommandId.offset => l.cmdDescOffset,
      CommandId.move => l.cmdDescMove,
      CommandId.copy => l.cmdDescCopy,
      CommandId.rotate => l.cmdDescRotate,
      CommandId.mirror => l.cmdDescMirror,
      CommandId.scale => l.cmdDescScale,
      CommandId.paste => l.cmdDescPaste,
      CommandId.duplicate => l.cmdDescDuplicate,
      CommandId.undo => l.cmdDescUndo,
      CommandId.redo => l.cmdDescRedo,
      CommandId.erase => l.cmdDescErase,
      CommandId.selectAll => l.cmdDescSelectAll,
      CommandId.dim => l.cmdDescDim,
      CommandId.dimH => l.cmdDescDimH,
      CommandId.dimV => l.cmdDescDimV,
      CommandId.dimR => l.cmdDescDimR,
      CommandId.dimD => l.cmdDescDimD,
      CommandId.dimA => l.cmdDescDimA,
      CommandId.zoomIn => l.cmdDescZoomIn,
      CommandId.zoomOut => l.cmdDescZoomOut,
      CommandId.fit => l.cmdDescFit,
      CommandId.rulers => l.cmdDescRulers,
      CommandId.unit => l.cmdDescUnit,
      CommandId.grid => l.cmdDescGrid,
      CommandId.snap => l.cmdDescSnap,
      CommandId.endpoint => l.cmdDescEndpoint,
      CommandId.midpoint => l.cmdDescMidpoint,
      CommandId.center => l.cmdDescCenter,
      CommandId.intersection => l.cmdDescIntersection,
      CommandId.ortho => l.cmdDescOrtho,
      CommandId.help => l.cmdDescHelp,
    };

String noticeText(AppLocalizations l, Notice n, String? arg) => switch (n) {
      Notice.unknownCommand => l.noticeUnknownCommand(arg ?? ''),
      Notice.offsetUnsupported => l.noticeOffsetUnsupported,
      Notice.offsetTooSmall => l.noticeOffsetTooSmall,
      Notice.offsetInvalid => l.noticeOffsetInvalid,
      Notice.dimNeedsCircle => l.noticeDimNeedsCircle,
      Notice.dimNeedsLine => l.noticeDimNeedsLine,
      Notice.dimParallel => l.noticeDimParallel,
      Notice.arcCollinear => l.noticeArcCollinear,
      Notice.polylineTooShort => l.noticePolylineTooShort,
      Notice.nothingSelected => l.noticeNothingSelected,
      Notice.badValue => l.noticeBadValue(arg ?? ''),
      Notice.copied => l.noticeCopied(int.tryParse(arg ?? '') ?? 0),
    };

String offsetErrorText(AppLocalizations l, OffsetError e) => switch (e) {
      OffsetError.unsupported => l.noticeOffsetUnsupported,
      OffsetError.tooSmall => l.noticeOffsetTooSmall,
      OffsetError.invalid => l.noticeOffsetInvalid,
    };

String hintText(AppLocalizations l, ToolHint h) => switch (h) {
      ToolHint.none => '',
      ToolHint.lineStart => l.hintArcStart,
      ToolHint.lineNext => l.hintLineNext,
      ToolHint.rectFrom => l.hintRectFrom,
      ToolHint.rectTo => l.hintRectTo,
      ToolHint.circleCenter => l.hintCircleCenter,
      ToolHint.circleRadius => l.hintCircleRadius,
      ToolHint.arcStart => l.hintArcStart,
      ToolHint.arcThrough => l.hintArcThrough,
      ToolHint.arcEnd => l.hintArcEnd,
      ToolHint.arcCenter => l.hintArcCenter,
      ToolHint.arcFrom => l.hintArcFrom,
      ToolHint.arcTo => l.hintArcTo,
      ToolHint.polyNext => l.hintPolyNext,
      ToolHint.offsetPick => l.hintOffsetPick,
      ToolHint.offsetSide => l.hintOffsetSide,
      ToolHint.dimFirst => l.hintDimFirst,
      ToolHint.dimSecond => l.hintDimSecond,
      ToolHint.dimPlace => l.hintDimPlace,
      ToolHint.dimPickCircle => l.hintDimPickCircle,
      ToolHint.dimPlaceText => l.hintDimPlaceText,
      ToolHint.dimPickLine1 => l.hintDimPickLine1,
      ToolHint.dimPickLine2 => l.hintDimPickLine2,
      ToolHint.dimPlaceArc => l.hintDimPlaceArc,
      ToolHint.xfPick => l.hintXfPick,
      ToolHint.xfBase => l.hintXfBase,
      ToolHint.xfMoveTo => l.hintXfMoveTo,
      ToolHint.xfRotate => l.hintXfRotate,
      ToolHint.xfScale => l.hintXfScale,
      ToolHint.xfMirrorFrom => l.hintXfMirrorFrom,
      ToolHint.xfMirrorTo => l.hintXfMirrorTo,
      ToolHint.pastePlace => l.hintPastePlace,
    };
