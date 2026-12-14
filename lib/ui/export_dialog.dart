import 'package:flutter/material.dart';

import '../core/exporters.dart';
import '../core/units.dart';
import '../l10n/app_localizations.dart';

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
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;

    Widget label(String text) => Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Text(text, style: TextStyle(fontSize: 12, color: muted)),
        );

    Widget check(String text, bool value, ValueChanged<bool> onChanged, {bool enabled = true}) =>
        CheckboxListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(text),
          value: value,
          onChanged: enabled ? (v) => onChanged(v ?? false) : null,
        );

    final isPng = o.format == ExportFormat.png;
    final isDxf = o.format == ExportFormat.dxf;

    return AlertDialog(
      title: Text(l.exportTitle),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              label(l.exportFormat),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<ExportFormat>(
                  showSelectedIcon: false,
                  segments: [
                    for (final f in ExportFormat.values)
                      ButtonSegment(value: f, label: Text(f.name.toUpperCase())),
                  ],
                  selected: {o.format},
                  onSelectionChanged: (s) => setState(() => o = o.copyWith(format: s.first)),
                ),
              ),
              const SizedBox(height: 8),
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
              if (isDxf) ...[
                label(l.exportUnit),
                SegmentedButton<LengthUnit>(
                  showSelectedIcon: false,
                  segments: [
                    for (final u in LengthUnit.values)
                      ButtonSegment(value: u, label: Text(u.symbol)),
                  ],
                  selected: {o.unit},
                  onSelectionChanged: (s) => setState(() => o = o.copyWith(unit: s.first)),
                ),
              ],
              if (isPng) ...[
                label(l.exportPngResolution),
                SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: 1, label: Text('1x')),
                    ButtonSegment(value: 2, label: Text('2x')),
                    ButtonSegment(value: 4, label: Text('4x')),
                  ],
                  selected: {o.pngScale},
                  onSelectionChanged: (s) => setState(() => o = o.copyWith(pngScale: s.first)),
                ),
                label(l.exportBackground),
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: false, label: Text(l.exportBackgroundWhite)),
                    ButtonSegment(value: true, label: Text(l.exportBackgroundTransparent)),
                  ],
                  selected: {o.transparent},
                  onSelectionChanged: (s) => setState(() => o = o.copyWith(transparent: s.first)),
                ),
              ],
              if (o.includeDimensions && o.format != ExportFormat.png)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(l.exportDimsNote, style: TextStyle(fontSize: 12, color: muted)),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        FilledButton(onPressed: () => Navigator.pop(context, o), child: Text(l.exportAction)),
      ],
    );
  }
}
