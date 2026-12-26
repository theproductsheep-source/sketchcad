import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../core/theme.dart';
import '../l10n/app_localizations.dart';
import '../ui/adaptive.dart';
import '../ui/controls.dart';
import '../ui/labels.dart';
import '../ui/sk_icons.dart';
import 'layers.dart';
import 'properties.dart';
import 'tool_actions.dart';
import 'tool_options.dart';
import 'top_bar.dart';

/// Quanto cabe na faixa. O formato depende só da largura, para os botões não
/// mudarem de lugar ao trocar de ferramenta.
enum _RibbonFit {
  /// Tudo à vista.
  full,

  /// O estilo num botão só.
  compact,

  /// Além disso, a camada só com a cor e os últimos grupos no botão Mais.
  narrow;

  static _RibbonFit of(double width, {required bool touch}) {
    if (touch) return width >= 1280 ? compact : narrow;
    if (width >= 1400) return full;
    return width >= 1220 ? compact : narrow;
  }
}

/// Grupos que ficam à vista na faixa estreita; os outros vão para o Mais.
int _narrowGroups(EditorTab tab) => switch (tab) {
      EditorTab.draw || EditorTab.modify => 2,
      EditorTab.annotate => 1,
      EditorTab.view || EditorTab.object => 99,
    };

/// Faixa de ferramentas: os grupos da aba aberta, as opções da ferramenta
/// ativa e, sempre à direita, a camada e o estilo.
class Ribbon extends StatefulWidget {
  const Ribbon({super.key, required this.actions});

  final EditorActions actions;

  @override
  State<Ribbon> createState() => _RibbonState();
}

class _RibbonState extends State<Ribbon> {
  final GlobalKey _optionsKey = GlobalKey();

  EditorActions get actions => widget.actions;

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    final l = AppLocalizations.of(context)!;
    final format = formFactor(context);
    final touch = format.touch;
    return Container(
      height: touch ? 76 : 64,
      decoration: BoxDecoration(
        color: c.panel,
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: ListenableBuilder(
        listenable: actions.changes,
        builder: (context, _) {
          final controller = actions.controller;
          final tab = actions.tabs.tab;
          final shape = controller.selected;
          final measures = !touch && tab == EditorTab.object && shape != null
              ? geometryFields(context, controller, shape).where((f) => f.main).toList()
              : const <GeometryField>[];
          final fit = _RibbonFit.of(MediaQuery.sizeOf(context).width, touch: touch);
          final narrow = fit == _RibbonFit.narrow;
          final options = ribbonToolOptions(context, controller, tab, narrow: narrow);
          final groups = toolGroups(context, controller, tab, panels: !touch);
          final shown = narrow ? _narrowGroups(tab) : groups.length;
          final hidden = [for (final g in groups.skip(shown)) ...g.actions];
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _RevealingScroll(
                  revealKey: options.isEmpty ? null : _optionsKey,
                  revealFor: controller.tool,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final group in groups.take(shown))
                        _RibbonGroup(
                          label: group.label,
                          children: [for (final a in group.actions) _RibbonButton(action: a)],
                        ),
                      if (hidden.isNotEmpty)
                        _RibbonGroup(
                          label: l.groupMore,
                          children: [_RibbonButton(action: _moreAction(l, hidden))],
                        ),
                      if (measures.isNotEmpty)
                        _RibbonGroup(
                          label: l.groupMeasures,
                          gap: 8,
                          children: [
                            for (final field in measures) SizedBox(width: 128, child: field.child),
                          ],
                        ),
                      if (options.isNotEmpty)
                        _RibbonGroup(
                          key: _optionsKey,
                          label: toolLabel(l, controller.tool),
                          gap: 8,
                          children: options,
                        ),
                    ],
                  ),
                ),
              ),
              _RibbonGroup(
                label: l.layer,
                dividerLeft: true,
                children: [
                  SizedBox(
                    width: switch (fit) {
                      _RibbonFit.full => 160,
                      _RibbonFit.compact => 144,
                      _RibbonFit.narrow => 56,
                    },
                    child: LayerSelect(
                      controller: controller,
                      showSwatch: true,
                      showName: !narrow,
                    ),
                  ),
                ],
              ),
              if (fit == _RibbonFit.full)
                _RibbonGroup(
                  label: styleTitle(l, controller),
                  dividerLeft: true,
                  gap: 8,
                  children: [
                    StyleColorDots(controller: controller),
                    SizedBox(
                      width: 108,
                      child: StyleWidthField(controller: controller, label: l.lineWidth),
                    ),
                    SizedBox(width: 108, child: StyleDashSelect(controller: controller)),
                  ],
                )
              else
                _RibbonGroup(
                  label: l.style,
                  dividerLeft: true,
                  children: [StyleButton(controller: controller)],
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Os botões que não cabem na faixa estreita, num menu com nome e ícone.
ToolAction _moreAction(AppLocalizations l, List<ToolAction> hidden) => ToolAction(
      icon: SkIcon.more,
      label: l.moreTools,
      selected: hidden.any((a) => a.selected),
      menu: [
        for (final a in hidden)
          SkMenuItem(a.onTap ?? () {}, a.label, icon: a.icon, enabled: a.onTap != null),
      ],
    );

/// Rolagem horizontal que traz para a vista o grupo [revealKey] sempre que
/// [revealFor] muda, e volta ao começo quando ele some.
class _RevealingScroll extends StatefulWidget {
  const _RevealingScroll({
    required this.revealKey,
    required this.revealFor,
    required this.child,
  });

  final GlobalKey? revealKey;
  final Object revealFor;
  final Widget child;

  @override
  State<_RevealingScroll> createState() => _RevealingScrollState();
}

class _RevealingScrollState extends State<_RevealingScroll> {
  final ScrollController _scroll = ScrollController();

  @override
  void didUpdateWidget(_RevealingScroll old) {
    super.didUpdateWidget(old);
    if (old.revealFor != widget.revealFor || old.revealKey != widget.revealKey) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
    }
  }

  void _reveal() {
    if (!mounted || !_scroll.hasClients) return;
    var target = 0.0;
    final group = widget.revealKey?.currentContext?.findRenderObject();
    if (group != null) {
      final viewport = RenderAbstractViewport.of(group);
      // Até o fim do grupo aparecer, sem esconder o começo dele.
      target = math.min(
        viewport.getOffsetToReveal(group, 1).offset,
        viewport.getOffsetToReveal(group, 0).offset,
      );
    }
    _scroll.animateTo(
      target.clamp(0, _scroll.position.maxScrollExtent).toDouble(),
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        child: widget.child,
      );
}

class _RibbonGroup extends StatelessWidget {
  const _RibbonGroup({
    super.key,
    required this.label,
    required this.children,
    this.dividerLeft = false,
    this.gap = 2,
  });

  final String label;
  final List<Widget> children;
  final bool dividerLeft;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    final touch = formFactor(context).touch;
    final side = BorderSide(color: c.line);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: touch ? 6 : 12),
      decoration: BoxDecoration(
        border: dividerLeft ? Border(left: side) : Border(right: side),
      ),
      child: Column(
        children: [
          SizedBox(
            height: touch ? 54 : 40,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (i, child) in children.indexed) ...[
                  if (i > 0) SizedBox(width: gap),
                  child,
                ],
              ],
            ),
          ),
          Text(label, maxLines: 1, style: SkText.label.copyWith(color: c.muted)),
        ],
      ),
    );
  }
}

class _RibbonButton extends StatelessWidget {
  const _RibbonButton({required this.action});

  final ToolAction action;

  @override
  Widget build(BuildContext context) => SkIconButton(
        icon: action.icon,
        tooltip: action.label,
        action: action.shortcut,
        size: UiMetrics.of(context).toolButton,
        selected: action.selected,
        chevron: action.menu != null,
        onPressed: action.enabled ? () => action.run(context) : null,
      );
}

/// Ferramenta com ícone e nome, na barra de baixo do celular. Com
/// [showLabel] falso (celular deitado), só o ícone.
class PhoneToolButton extends StatelessWidget {
  const PhoneToolButton({super.key, required this.action, this.showLabel = true});

  final ToolAction action;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    if (!showLabel) return _RibbonButton(action: action);
    final c = CadColors.of(context);
    final color = action.enabled ? c.stroke : c.muted.withValues(alpha: 0.6);
    return Semantics(
      button: true,
      selected: action.selected,
      child: Material(
        color: action.selected ? c.accentTint : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          side: action.selected ? BorderSide(color: c.accent) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: action.enabled ? () => action.run(context, above: true) : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 56, minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ToolGlyph(action: action, color: color),
                  const SizedBox(height: 2),
                  Text(action.label, maxLines: 1, style: SkText.label.copyWith(color: color)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ícone de uma ferramenta, com a setinha quando ela abre um menu.
class ToolGlyph extends StatelessWidget {
  const ToolGlyph({super.key, required this.action, required this.color});

  final ToolAction action;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (action.menu != null) const SizedBox(width: 12),
          SkIconView(action.icon, color: color),
          if (action.menu != null) SkIconView(SkIcon.chevronDown, size: 12, color: color),
        ],
      );
}
