import 'package:flutter/material.dart';

import '../core/exporters.dart';
import '../core/theme.dart';
import '../core/units.dart';
import '../l10n/app_localizations.dart';
import 'adaptive.dart';
import 'controls.dart';

/// Diálogo "Exportar": formato e opções. Devolve as escolhas, ou nulo se
/// o usuário cancelar.
Future<ExportOptions?> showExportDialog(
  BuildContext context, {
  required ExportOptions initial,
  required bool hasSelection,
  required bool hasPerspective,
}) {
  return showDialog<ExportOptions>(
    context: context,
    builder: (_) => _ExportDialog(
      initial: initial,
      hasSelection: hasSelection,
      hasPerspective: hasPerspective,
    ),
  );
}

class _ExportDialog extends StatefulWidget {
  const _ExportDialog({
    required this.initial,
    required this.hasSelection,
    required this.hasPerspective,
  });

  final ExportOptions initial;
  final bool hasSelection;
  final bool hasPerspective;

  @override
  State<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<_ExportDialog> {
  late ExportOptions o = widget.initial.copyWith(
    onlySelection: widget.initial.onlySelection && widget.hasSelection,
    includePerspective: widget.initial.includePerspective && widget.hasPerspective,
  );

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);

    Widget field(String label, Widget control) => Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [SkLabel(label), control],
          ),
        );

    Widget check(String text, bool value, ValueChanged<bool> onChanged, {bool enabled = true}) =>
        InkWell(
          borderRadius: BorderRadius.circular(controlRadius),
          onTap: enabled ? () => onChanged(!value) : null,
          child: SizedBox(
            height: UiMetrics.of(context).control,
            child: Row(
              children: [
                Checkbox(value: value, onChanged: enabled ? (v) => onChanged(v ?? false) : null),
                Expanded(
                  child: Text(
                    text,
                    style: SkText.body.copyWith(color: enabled ? c.stroke : c.muted),
                  ),
                ),
              ],
            ),
          ),
        );

    return SkDialog(
      title: l.exportTitle,
      width: 440,
      actions: [
        OutlinedButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        FilledButton(onPressed: () => Navigator.pop(context, o), child: Text(l.exportAction)),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SkLabel(l.exportFormat),
          SkSegmented<ExportFormat>(
            value: o.format,
            options: {for (final f in ExportFormat.values) f: f.name.toUpperCase()},
            onChanged: (v) => setState(() => o = o.copyWith(format: v)),
          ),
          const SizedBox(height: 12),
          check(l.exportIncludeDims, o.includeDimensions,
              (v) => setState(() => o = o.copyWith(includeDimensions: v))),
          check(l.exportKeepLayers, o.keepLayers,
              (v) => setState(() => o = o.copyWith(keepLayers: v))),
          check(l.exportOnlySelection, o.onlySelection,
              (v) => setState(() => o = o.copyWith(onlySelection: v)),
              enabled: widget.hasSelection),
          if (widget.hasPerspective)
            check(l.exportIncludePerspective, o.includePerspective,
                (v) => setState(() => o = o.copyWith(includePerspective: v))),
          if (o.format == ExportFormat.dxf)
            field(
              l.exportUnit,
              SkSegmented<LengthUnit>(
                value: o.unit,
                options: {for (final u in LengthUnit.values) u: u.symbol},
                onChanged: (v) => setState(() => o = o.copyWith(unit: v)),
              ),
            ),
          if (o.format == ExportFormat.png) ...[
            field(
              l.exportPngResolution,
              SkSegmented<int>(
                value: o.pngScale,
                options: const {1: '1x', 2: '2x', 4: '4x'},
                onChanged: (v) => setState(() => o = o.copyWith(pngScale: v)),
              ),
            ),
            field(
              l.exportBackground,
              SkSegmented<bool>(
                value: o.transparent,
                options: {
                  false: l.exportBackgroundWhite,
                  true: l.exportBackgroundTransparent,
                },
                onChanged: (v) => setState(() => o = o.copyWith(transparent: v)),
              ),
            ),
          ],
          if (o.includeDimensions && o.format != ExportFormat.png)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(l.exportDimsNote, style: SkText.label.copyWith(color: c.muted)),
            ),
        ],
      ),
    );
  }
}
