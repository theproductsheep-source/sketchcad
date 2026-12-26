import 'package:flutter/material.dart';

import '../core/shortcuts.dart';
import '../core/theme.dart';
import '../core/units.dart';
import '../l10n/app_localizations.dart';
import '../ui/adaptive.dart';
import '../ui/controls.dart';
import '../ui/sk_icons.dart';
import 'editor_controller.dart';
import 'snap_options.dart';

/// Barra de baixo: coordenadas (computador) e botão de comandos (tablet),
/// captura, unidade e zoom.
class EditorStatusBar extends StatelessWidget {
  const EditorStatusBar({super.key, required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    final l = AppLocalizations.of(context)!;
    final touch = formFactor(context).touch;
    final height = touch ? 44.0 : 20.0;
    // No toque, estes botões já têm o nome escrito e não precisam de dica.
    Widget desktopTip(String message, AppAction action, Widget child) =>
        touch ? child : SkTooltip(message: message, action: action, child: child);

    return Container(
      height: touch ? 48 : 28,
      padding: EdgeInsets.symmetric(horizontal: touch ? 8 : 12),
      decoration: BoxDecoration(
        color: c.panel,
        border: Border(top: BorderSide(color: c.line)),
      ),
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final precision = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SkTooltip(
                message: l.snapToGrid,
                action: AppAction.toggleGrid,
                child: SkToggle(
                  label: l.snapGrid,
                  selected: controller.snapGrid,
                  onTap: controller.toggleSnapGrid,
                  height: height,
                  padding: touch ? 12 : 8,
                ),
              ),
              const SizedBox(width: 4),
              // No computador abre a lista; no toque liga e desliga todos, e a
              // lista fica nas abas Anotar e Exibir.
              Builder(
                builder: (context) => desktopTip(
                  l.snapPointsTip,
                  AppAction.togglePoints,
                  SkToggle(
                    label: l.snap,
                    selected: controller.snapPointsOn,
                    chevron: !touch,
                    onTap: touch
                        ? controller.toggleSnapPoints
                        : () => showSnapMenu(context, controller),
                    height: height,
                    padding: touch ? 12 : 8,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              desktopTip(
                l.snapOrtho,
                AppAction.toggleOrtho,
                SkToggle(
                  label: l.snapOrtho,
                  selected: controller.ortho,
                  onTap: controller.toggleOrtho,
                  height: height,
                  padding: touch ? 12 : 8,
                ),
              ),
            ],
          );
          final view = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (touch)
                SkIconButton(
                  icon: SkIcon.command,
                  tooltip: l.commandsOpen,
                  selected: controller.commandBarOpen,
                  size: 44,
                  onPressed: controller.commandBarOpen
                      ? controller.closeCommandBar
                      : controller.openCommandBar,
                ),
              UnitMenu(controller: controller, height: height),
              ZoomControls(controller: controller, size: touch ? 44 : 24),
            ],
          );
          if (touch) {
            return Row(
              children: [
                precision,
                const SizedBox(width: 12),
                Expanded(child: CoordinatesLabel(controller: controller)),
                view,
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: CoordinatesLabel(controller: controller)),
              precision,
              Expanded(child: Align(alignment: Alignment.centerRight, child: view)),
            ],
          );
        },
      ),
    );
  }
}

/// Coordenadas do cursor na unidade do desenho; vazio sem cursor.
class CoordinatesLabel extends StatelessWidget {
  const CoordinatesLabel({super.key, required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final p = controller.cursor;
        final unit = controller.document.unit;
        return Text(
          p == null
              ? ''
              : 'X ${unit.formatNumber(p.x, locale)}  Y ${unit.formatNumber(p.y, locale)} '
                  '${unit.symbol}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: SkText.body.copyWith(color: CadColors.of(context).muted),
        );
      },
    );
  }
}

/// Seletor da unidade do desenho (mm, cm, m).
class UnitMenu extends StatelessWidget {
  const UnitMenu({super.key, required this.controller, required this.height});

  final EditorController controller;
  final double height;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: AppLocalizations.of(context)!.unitLabel,
        child: Builder(
          builder: (context) => SkToggle(
            label: controller.document.unit.symbol,
            selected: false,
            chevron: true,
            height: height,
            padding: 8,
            onTap: () async {
              final unit = await showSkMenu<LengthUnit>(
                context,
                [
                  for (final u in LengthUnit.values)
                    SkMenuItem(u, u.symbol, checked: controller.document.unit == u),
                ],
                above: true,
                minWidth: 96,
              );
              if (unit != null) controller.setUnit(unit);
            },
          ),
        ),
      );
}

/// Menos, porcentagem, mais e ajustar à tela.
class ZoomControls extends StatelessWidget {
  const ZoomControls({super.key, required this.controller, required this.size});

  final EditorController controller;
  final double size;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final icon = size > 40 ? 24.0 : 18.0;
    SkIconButton button(SkIcon glyph, String tooltip, AppAction action, VoidCallback onTap) =>
        SkIconButton(
          icon: glyph,
          tooltip: tooltip,
          action: action,
          size: size,
          iconSize: icon,
          onPressed: onTap,
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        button(SkIcon.zoomOut, l.zoomOut, AppAction.zoomOut, () => controller.zoomBy(0.8)),
        Tooltip(
          message: l.zoomLevel,
          child: SizedBox(
            width: 44,
            child: Text(
              '${controller.zoomPercent.round()}%',
              textAlign: TextAlign.center,
              maxLines: 1,
            ),
          ),
        ),
        button(SkIcon.zoomIn, l.zoomIn, AppAction.zoomIn, () => controller.zoomBy(1.25)),
        button(SkIcon.fit, l.fitView, AppAction.fitView, () => controller.fit(controller.viewSize)),
      ],
    );
  }
}
