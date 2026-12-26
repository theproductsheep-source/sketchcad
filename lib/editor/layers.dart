import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../l10n/app_localizations.dart';
import '../ui/adaptive.dart';
import '../ui/color_swatches.dart';
import '../ui/controls.dart';
import '../ui/labels.dart';
import '../ui/shape_painting.dart';
import '../ui/sk_icons.dart';
import 'editor_controller.dart';
import 'properties.dart' show PanelTitle;

/// Quadradinho com a cor da camada.
class LayerSwatch extends StatelessWidget {
  const LayerSwatch({super.key, required this.color, this.size = 12});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: CadColors.of(context).line),
        ),
      );
}

/// Camada da seleção ou, sem seleção, a camada onde os objetos novos nascem.
class LayerSelect extends StatelessWidget {
  const LayerSelect({
    super.key,
    required this.controller,
    this.showSwatch = false,
    this.showName = true,
  });

  final EditorController controller;

  /// Na faixa, a caixa mostra a cor da camada; na estreita, só a cor.
  final bool showSwatch;
  final bool showName;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    final doc = controller.document;
    return SkSelect<int>(
      tooltip: l.layer,
      value: controller.currentLayer,
      placeholder: l.mixedValues,
      options: {for (var i = 0; i < doc.layerCount; i++) i: layerDisplayName(l, doc, i)},
      leading: (i) => LayerSwatch(color: layerBaseColor(c, doc.layers[i])),
      showLeading: showSwatch,
      showValue: showName || controller.currentLayer == null,
      onChanged: controller.setCurrentLayer,
    );
  }
}

/// Exclui a camada [index]; se ela tiver objetos, pergunta antes.
Future<void> removeLayer(BuildContext context, EditorController controller, int index) async {
  final l = AppLocalizations.of(context)!;
  final doc = controller.document;
  final count = doc.shapesOnLayer(index);
  if (count > 0) {
    final ok = await confirmDialog(
      context,
      title: l.layerDeleteTitle,
      body: l.layerDeleteBody(layerDisplayName(l, doc, index), count),
      confirm: l.delete,
    );
    if (!ok) return;
  }
  controller.removeLayer(index);
}

/// As camadas do desenho. A ativa tem o menu com renomear, cor e excluir, que
/// também abre com o botão direito ou um toque longo em qualquer uma.
class LayerList extends StatelessWidget {
  const LayerList({super.key, required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < controller.document.layerCount; i++)
            _LayerRow(controller: controller, index: i),
        ],
      );
}

class _LayerRow extends StatelessWidget {
  const _LayerRow({required this.controller, required this.index});

  final EditorController controller;
  final int index;

  Future<void> _rename(BuildContext context) async {
    final l = AppLocalizations.of(context)!;
    final name = await promptNameDialog(
      context,
      title: l.layerRename,
      initial: layerDisplayName(l, controller.document, index),
      allowEmpty: true,
    );
    if (name != null) controller.renameLayer(index, name);
  }

  Future<void> _pickColor(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => SkDialog(
        title: l.layerColor,
        width: 340,
        child: ColorSwatches(
          value: controller.document.layers[index].color,
          autoLabel: l.colorAuto,
          onChanged: (v) {
            controller.setLayerColor(index, v);
            Navigator.pop(dialogContext);
          },
        ),
      ),
    );
  }

  Future<void> _menu(BuildContext context) async {
    final l = AppLocalizations.of(context)!;
    final action = await showSkMenu<Future<void> Function()>(context, [
      SkMenuItem(() => _rename(context), l.layerRename, icon: SkIcon.rename),
      SkMenuItem(() => _pickColor(context), l.layerColor, icon: SkIcon.colorCustom),
      if (controller.document.layerCount > 1)
        SkMenuItem(
          () => removeLayer(context, controller, index),
          l.delete,
          icon: SkIcon.layerRemove,
          danger: true,
        ),
    ]);
    if (action != null && context.mounted) await action();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = CadColors.of(context);
    final doc = controller.document;
    final layer = doc.layers[index];
    final active = controller.activeLayer == index;
    final touch = formFactor(context).touch;
    final name = layerDisplayName(l, doc, index);
    final button = touch ? 44.0 : 28.0;

    return Semantics(
      selected: active,
      child: Material(
        color: active ? c.accentTint : Colors.transparent,
        borderRadius: BorderRadius.circular(controlRadius),
        child: InkWell(
          borderRadius: BorderRadius.circular(controlRadius),
          onTap: () => controller.setActiveLayer(index),
          onLongPress: () => _menu(context),
          onSecondaryTap: () => _menu(context),
          child: SizedBox(
            height: touch ? 48 : 28,
            child: Row(
              children: [
                Tooltip(
                  message: l.layerColor,
                  child: InkWell(
                    onTap: () => _pickColor(context),
                    child: SizedBox(
                      width: touch ? 40 : 28,
                      height: double.infinity,
                      child: Center(
                        child: LayerSwatch(
                          color: layerBaseColor(c, layer),
                          size: touch ? 16 : 12,
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SkText.strong.copyWith(color: layer.visible ? c.stroke : c.muted),
                  ),
                ),
                if (active)
                  Builder(
                    builder: (context) => SkIconButton(
                      icon: SkIcon.more,
                      tooltip: l.layerOptions,
                      size: button,
                      iconSize: touch ? 24 : 18,
                      onPressed: () => _menu(context),
                    ),
                  ),
                SkIconButton(
                  icon: layer.visible ? SkIcon.layerShow : SkIcon.layerHide,
                  tooltip: name,
                  size: button,
                  iconSize: touch ? 24 : 18,
                  color: layer.visible ? null : c.muted,
                  onPressed: () => controller.setLayerVisible(index, !layer.visible),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Camadas no tablet e no celular, com Adicionar e Remover embaixo.
class LayersSheet extends StatelessWidget {
  const LayersSheet({super.key, required this.controller, required this.onClose});

  final EditorController controller;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelTitle(title: l.layers, onClose: onClose),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                children: [
                  LayerList(controller: controller),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: controller.addLayer,
                          child: Text(l.add),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: controller.document.layerCount > 1
                              ? () => removeLayer(context, controller, controller.activeLayer)
                              : null,
                          child: Text(l.remove),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
