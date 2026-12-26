import 'package:flutter/material.dart';

import '../core/shortcuts.dart';
import '../core/theme.dart';
import '../l10n/app_localizations.dart';
import '../ui/adaptive.dart';
import '../ui/controls.dart';
import '../ui/sk_icons.dart';
import 'editor_controller.dart';

/// Um tipo de ponto de captura, com o estado atual.
typedef SnapOption = ({
  SkIcon icon,
  String label,
  bool on,
  VoidCallback toggle,
  AppAction shortcut,
});

List<SnapOption> snapKinds(AppLocalizations l, EditorController c) => [
      (
        icon: SkIcon.snapEnd,
        label: l.snapChipEndpoint,
        on: c.snapEndpoint,
        toggle: c.toggleSnapEndpoint,
        shortcut: AppAction.toggleEndpoint,
      ),
      (
        icon: SkIcon.snapMid,
        label: l.snapChipMidpoint,
        on: c.snapMidpoint,
        toggle: c.toggleSnapMidpoint,
        shortcut: AppAction.toggleMidpoint,
      ),
      (
        icon: SkIcon.snapCenter,
        label: l.snapChipCenter,
        on: c.snapCenter,
        toggle: c.toggleSnapCenter,
        shortcut: AppAction.toggleCenter,
      ),
      (
        icon: SkIcon.snapInter,
        label: l.snapChipIntersection,
        on: c.snapIntersection,
        toggle: c.toggleSnapIntersection,
        shortcut: AppAction.toggleIntersection,
      ),
    ];

/// Espaçamentos da grade para um seletor; 0 é o automático.
Map<double, String> gridStepOptions(BuildContext context, EditorController c) {
  final l = AppLocalizations.of(context)!;
  final locale = Localizations.localeOf(context).toLanguageTag();
  return {
    0: l.gridAuto,
    for (final step in {
      ...EditorController.gridSteps,
      if (c.customGridMm != null) c.customGridMm!,
    }.toList()
      ..sort())
      step: c.document.unit.format(step, locale),
  };
}

/// Lista dos tipos de captura, colada no botão Snap. Fica aberta enquanto a
/// pessoa liga e desliga as opções.
Future<void> showSnapMenu(BuildContext context, EditorController controller) {
  final box = context.findRenderObject()! as RenderBox;
  final overlay = Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
  final origin = box.localToGlobal(Offset.zero, ancestor: overlay);
  return showDialog<void>(
    context: context,
    barrierColor: Colors.transparent,
    builder: (dialogContext) => Stack(
      children: [
        Positioned(
          left: origin.dx,
          bottom: overlay.size.height - origin.dy + 4,
          width: 220,
          child: SkCard(
            padding: const EdgeInsets.all(4),
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                final l = AppLocalizations.of(context)!;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final s in snapKinds(l, controller))
                      _SnapRow(icon: s.icon, label: s.label, on: s.on, onTap: s.toggle),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 4),
                      child: Divider(),
                    ),
                    _SnapRow(
                      icon: SkIcon.snapOptions,
                      label: l.snapOptions,
                      on: false,
                      onTap: () {
                        Navigator.pop(dialogContext);
                        showSnapOptionsDialog(context, controller);
                      },
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    ),
  );
}

class _SnapRow extends StatelessWidget {
  const _SnapRow({required this.icon, required this.label, required this.on, required this.onTap});

  final SkIcon icon;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    return Semantics(
      checked: on,
      child: InkWell(
        borderRadius: BorderRadius.circular(controlRadius),
        onTap: onTap,
        child: Container(
          height: UiMetrics.of(context).menuItem,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              SkIconView(icon, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text(label, overflow: TextOverflow.ellipsis)),
              if (on) SkIconView(SkIcon.check, size: 16, color: c.accent),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opções de captura: tipos de ponto, distância, espaçamento da grade e o que
/// aparece em volta do desenho.
Future<void> showSnapOptionsDialog(BuildContext context, EditorController controller) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final l = AppLocalizations.of(context)!;
        final c = controller;
        return SkDialog(
          title: l.snapOptions,
          actions: [
            FilledButton(onPressed: () => Navigator.pop(dialogContext), child: Text(l.done)),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SkSwitchRow(label: l.snapToGrid, value: c.snapGrid, onTap: c.toggleSnapGrid),
              SkSwitchRow(
                label: l.snapEndpoint,
                value: c.snapEndpoint,
                onTap: c.toggleSnapEndpoint,
              ),
              SkSwitchRow(
                label: l.snapMidpoint,
                value: c.snapMidpoint,
                onTap: c.toggleSnapMidpoint,
              ),
              SkSwitchRow(label: l.snapCenter, value: c.snapCenter, onTap: c.toggleSnapCenter),
              SkSwitchRow(
                label: l.snapIntersection,
                value: c.snapIntersection,
                onTap: c.toggleSnapIntersection,
              ),
              SkSwitchRow(label: l.snapOrtho, value: c.ortho, onTap: c.toggleOrtho),
              const SizedBox(height: 12),
              SkLabel(l.snapDistance),
              SkSegmented<double>(
                value: c.snapRadiusPx,
                options: {for (final r in EditorController.snapRadii) r: '${r.round()} px'},
                onChanged: c.setSnapRadius,
              ),
              const SizedBox(height: 12),
              SkLabel(l.gridSpacing),
              SkSelect<double>(
                value: c.customGridMm ?? 0,
                options: gridStepOptions(context, c),
                onChanged: (v) => c.setGridStep(v == 0 ? null : v),
              ),
              const SizedBox(height: 12),
              SkSwitchRow(label: l.showGrid, value: c.showGrid, onTap: c.toggleShowGrid),
              SkSwitchRow(label: l.showRulers, value: c.showRulers, onTap: c.toggleRulers),
            ],
          ),
        );
      },
    ),
  );
}
