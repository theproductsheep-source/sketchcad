import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app.dart';
import '../core/shortcuts.dart';
import '../core/theme.dart';
import '../l10n/app_localizations.dart';
import 'adaptive.dart';
import 'sk_icons.dart';

/// Dica com o nome do botão e, no computador, a tecla de atalho atual de
/// [action]. Sem atalho, e nas telas de toque, mostra só o nome.
class SkTooltip extends StatelessWidget {
  const SkTooltip({super.key, required this.message, this.action, required this.child});

  final String message;
  final AppAction? action;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final action = this.action;
    if (action == null || formFactor(context).touch) {
      return Tooltip(message: message, child: child);
    }
    final shortcuts = AppScope.of(context).settings.shortcuts;
    return ListenableBuilder(
      listenable: shortcuts,
      builder: (context, child) {
        final combo = shortcuts.bindingsOf(action).firstOrNull;
        if (combo == null) return Tooltip(message: message, child: child);
        return Tooltip(
          richMessage: TextSpan(
            text: message,
            children: [_KeySpan(combo.label, CadColors.of(context))],
          ),
          child: child,
        );
      },
      child: child,
    );
  }
}

/// A tecla dentro da dica, numa caixinha.
class _KeySpan extends WidgetSpan {
  _KeySpan(String label, CadColors c)
      : super(
          alignment: PlaceholderAlignment.middle,
          child: Container(
            margin: const EdgeInsets.only(left: 8),
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: c.panel.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              label,
              style: SkText.label.copyWith(
                color: c.panel,
                fontFamily: uiFont,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        );

  /// O leitor de tela continua lendo só o nome do botão.
  @override
  void computeToPlainText(
    StringBuffer buffer, {
    bool includeSemanticsLabels = true,
    bool includePlaceholders = true,
  }) {}
}

/// Botão só com ícone. Marcado ([selected]) ganha o fundo e a borda de
/// destaque; [chevron] mostra que ele abre um menu.
class SkIconButton extends StatelessWidget {
  const SkIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.action,
    this.selected = false,
    this.chevron = false,
    this.size,
    this.iconSize = 24,
    this.color,
  });

  final SkIcon icon;
  final String tooltip;
  final VoidCallback? onPressed;

  /// Ação cujo atalho aparece na dica, ao lado do nome.
  final AppAction? action;
  final bool selected;
  final bool chevron;

  /// Lado do botão; por padrão, o dos botões das barras.
  final double? size;
  final double iconSize;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    final side = size ?? UiMetrics.of(context).button;
    final button = IconButton(
      onPressed: onPressed,
      isSelected: selected,
      iconSize: iconSize,
      constraints: BoxConstraints.tightFor(width: side, height: side),
      style: ButtonStyle(
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        fixedSize: WidgetStatePropertyAll(Size.square(side)),
        minimumSize: WidgetStatePropertyAll(Size.square(side)),
        backgroundColor: WidgetStatePropertyAll(selected ? c.accentTint : Colors.transparent),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled)
              ? c.muted.withValues(alpha: 0.45)
              : color ?? c.stroke,
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(controlRadius),
            side: selected ? BorderSide(color: c.accent) : BorderSide.none,
          ),
        ),
      ),
      icon: chevron
          ? SizedBox.square(
              dimension: iconSize,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  SkIconView(icon),
                  const Positioned(
                    right: -8,
                    bottom: -8,
                    child: SkIconView(SkIcon.chevronDown, size: 14),
                  ),
                ],
              ),
            )
          : SkIconView(icon),
    );
    return SkTooltip(message: tooltip, action: action, child: button);
  }
}

/// Botão de texto que fica marcado: abas e opções como Grade e Ortogonal.
/// Com [solid], o marcado usa a cor de destaque cheia (aba do objeto).
class SkToggle extends StatelessWidget {
  const SkToggle({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.solid = false,
    this.chevron = false,
    this.height,
    this.padding,
    this.style = SkText.body,
    this.outlined = false,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final bool solid;
  final bool chevron;
  final double? height;
  final double? padding;
  final TextStyle style;

  /// Borda em volta quando não está marcado.
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    final background = !selected
        ? Colors.transparent
        : solid
            ? c.accent
            : c.accentTint;
    final color = !selected
        ? c.muted
        : solid
            ? c.onAccent
            : c.stroke;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          side: outlined && !selected ? BorderSide(color: c.line) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            height: height ?? UiMetrics.of(context).control,
            padding: EdgeInsets.symmetric(horizontal: padding ?? 12),
            // Ocupa só o texto quando a largura é livre, e centraliza quando é fixa.
            child: Align(
              widthFactor: 1,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: style.copyWith(
                        color: color,
                        fontWeight: selected ? FontWeight.w500 : null,
                      ),
                    ),
                  ),
                  if (chevron) SkIconView(SkIcon.chevronDown, size: 16, color: color),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Uma opção de menu; nula em [showSkMenu] vira uma linha divisória.
class SkMenuItem<T> {
  const SkMenuItem(
    this.value,
    this.label, {
    this.icon,
    this.leading,
    this.hint,
    this.checked,
    this.danger = false,
    this.enabled = true,
  });

  final T value;
  final String label;
  final SkIcon? icon;
  final Widget? leading;

  /// Texto secundário à direita (por exemplo, o atalho de teclado).
  final String? hint;

  /// Mostra a marca de ligado; nulo quando não é uma opção de ligar.
  final bool? checked;
  final bool danger;
  final bool enabled;
}

/// Abre um menu colado no widget de [context]: embaixo dele ou, com [above],
/// em cima. Com [matchWidth], tem pelo menos a largura dele.
Future<T?> showSkMenu<T>(
  BuildContext context,
  List<SkMenuItem<T>?> items, {
  bool above = false,
  bool matchWidth = false,
  double minWidth = 160,
}) {
  final box = context.findRenderObject()! as RenderBox;
  final overlay = Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
  final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
  final rowHeight = UiMetrics.of(context).menuItem;
  final height = items.fold<double>(8, (h, i) => h + (i == null ? 9 : rowHeight));
  final top = above ? topLeft.dy - height - 4 : topLeft.dy + box.size.height + 4;
  final c = CadColors.of(context);

  return showMenu<T>(
    context: context,
    position: RelativeRect.fromLTRB(
      topLeft.dx,
      top,
      overlay.size.width - topLeft.dx - box.size.width,
      0,
    ),
    constraints: BoxConstraints(
      minWidth: matchWidth && box.size.width > minWidth ? box.size.width : minWidth,
      maxWidth: 340,
    ),
    items: [
      for (final item in items)
        if (item == null)
          const PopupMenuDivider(height: 9)
        else
          PopupMenuItem<T>(
            value: item.value,
            enabled: item.enabled,
            height: rowHeight,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: _MenuRow(item: item, colors: c),
          ),
    ],
  );
}

/// Abre [child] numa caixa de largura [width] logo abaixo do widget de
/// [context], alinhada à direita dele. Fecha no toque fora ou com Esc.
Future<void> showSkPopover(BuildContext context, {required double width, required Widget child}) {
  final box = context.findRenderObject()! as RenderBox;
  final navigator = Navigator.of(context);
  final overlay = navigator.overlay!.context.findRenderObject()! as RenderBox;
  final corner = box.localToGlobal(box.size.bottomRight(Offset.zero), ancestor: overlay);
  final c = CadColors.of(context);
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 120),
    transitionBuilder: (_, animation, __, child) => FadeTransition(opacity: animation, child: child),
    pageBuilder: (context, _, __) => Stack(
      children: [
        Positioned(
          top: corner.dy + 4,
          left: math.max(corner.dx - width, 8),
          width: width,
          child: Container(
            decoration: const BoxDecoration(
              borderRadius: BorderRadius.all(Radius.circular(surfaceRadius)),
              boxShadow: surfaceShadow,
            ),
            child: Material(
              color: c.panel,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(surfaceRadius),
                side: BorderSide(color: c.line),
              ),
              clipBehavior: Clip.antiAlias,
              child: child,
            ),
          ),
        ),
      ],
    ),
  );
}

class _MenuRow<T> extends StatelessWidget {
  const _MenuRow({required this.item, required this.colors});

  final SkMenuItem<T> item;
  final CadColors colors;

  @override
  Widget build(BuildContext context) {
    final color = !item.enabled
        ? colors.muted.withValues(alpha: 0.6)
        : item.danger
            ? Theme.of(context).colorScheme.error
            : colors.stroke;
    return Semantics(
      checked: item.checked,
      child: Row(
        children: [
          if (item.icon != null) ...[
            SkIconView(item.icon!, size: 20, color: color),
            const SizedBox(width: 8),
          ],
          if (item.leading != null) ...[item.leading!, const SizedBox(width: 8)],
          Expanded(
            child: Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SkText.body.copyWith(color: color),
            ),
          ),
          if (item.hint != null)
            Padding(
              padding: const EdgeInsets.only(left: 24),
              child: Text(item.hint!, style: SkText.label.copyWith(color: colors.muted)),
            ),
          if (item.checked ?? false)
            Padding(
              padding: const EdgeInsets.only(left: 16),
              child: SkIconView(SkIcon.check, size: 16, color: colors.accent),
            ),
        ],
      ),
    );
  }
}

/// Caixa com o valor escolhido e uma lista que abre no toque.
class SkSelect<T> extends StatelessWidget {
  const SkSelect({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.placeholder = '',
    this.leading,
    this.tooltip,
    this.label,
    this.showLeading = false,
    this.showValue = true,
  });

  /// Valor atual; nulo mostra [placeholder].
  final T? value;

  /// Valores e rótulos, na ordem da lista.
  final Map<T, String> options;

  /// Nulo desliga a caixa.
  final ValueChanged<T>? onChanged;
  final String placeholder;

  /// Marca de cada opção (por exemplo, a cor da camada).
  final Widget Function(T value)? leading;
  final String? tooltip;

  /// Nome do ajuste, dentro da caixa, antes do valor.
  final String? label;

  /// Mostra na caixa a marca da opção escolhida, com ou sem o texto dela.
  final bool showLeading;
  final bool showValue;

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    final enabled = onChanged != null;
    final current = value;
    final text = current == null ? placeholder : options[current] ?? placeholder;
    final box = Material(
      color: c.bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(controlRadius),
        side: BorderSide(color: c.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Builder(
        builder: (context) => InkWell(
          onTap: enabled
              ? () async {
                  final picked = await showSkMenu<(T,)>(
                    context,
                    [
                      for (final e in options.entries)
                        SkMenuItem(
                          (e.key,),
                          e.value,
                          leading: leading?.call(e.key),
                          checked: e.key == value,
                        ),
                    ],
                    matchWidth: true,
                    minWidth: 0,
                  );
                  if (picked != null) onChanged!(picked.$1);
                }
              : null,
          child: Container(
            height: UiMetrics.of(context).control,
            padding: EdgeInsets.only(left: UiMetrics.of(context).control > 40 ? 12 : 8, right: 6),
            child: Row(
              children: [
                if (label != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Text(label!, style: SkText.label.copyWith(color: c.muted)),
                  ),
                if (showLeading && current != null && leading != null) ...[
                  leading!(current),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    showValue ? text : '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SkText.body.copyWith(color: enabled ? c.stroke : c.muted),
                  ),
                ),
                SkIconView(SkIcon.chevronDown, size: 16, color: enabled ? c.stroke : c.muted),
              ],
            ),
          ),
        ),
      ),
    );
    return tooltip == null ? box : Tooltip(message: tooltip, child: box);
  }
}

/// Escolha entre poucas opções lado a lado.
class SkSegmented<T> extends StatelessWidget {
  const SkSegmented({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    return Container(
      height: UiMetrics.of(context).control,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: c.bg,
        borderRadius: BorderRadius.circular(controlRadius),
        border: Border.all(color: c.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final e in options.entries)
            Expanded(
              child: Semantics(
                button: true,
                selected: e.key == value,
                child: Material(
                  color: e.key == value ? c.panel : Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(controlRadius - 2),
                    side: e.key == value ? BorderSide(color: c.accent) : BorderSide.none,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => onChanged(e.key),
                    child: Center(
                      child: Text(
                        e.value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: e.key == value
                            ? SkText.strong.copyWith(color: c.stroke)
                            : SkText.body.copyWith(color: c.muted),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Campo de texto sem caixa própria, para dentro de uma caixa já desenhada.
InputDecoration bareDecoration({String? hint, TextStyle? hintStyle}) => InputDecoration(
      isCollapsed: true,
      contentPadding: EdgeInsets.zero,
      filled: false,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      hintText: hint,
      hintStyle: hintStyle,
      hintMaxLines: 1,
    );

/// Linha com rótulo e chave liga/desliga.
class SkSwitchRow extends StatelessWidget {
  const SkSwitchRow({super.key, required this.label, required this.value, required this.onTap});

  final String label;
  final bool value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    return Semantics(
      toggled: value,
      child: InkWell(
        borderRadius: BorderRadius.circular(controlRadius),
        onTap: onTap,
        child: SizedBox(
          height: UiMetrics.of(context).control,
          child: Row(
            children: [
              Expanded(child: Text(label, style: SkText.strong)),
              AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 38,
                height: 22,
                padding: const EdgeInsets.all(3),
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                decoration: BoxDecoration(
                  color: value ? c.accent : c.muted,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    color: value ? c.onAccent : c.panel,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Rótulo pequeno em cima de um campo.
class SkLabel extends StatelessWidget {
  const SkLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(text, style: SkText.label.copyWith(color: CadColors.of(context).muted)),
      );
}

/// Superfície flutuante sobre o desenho: cartões e barras de opções.
class SkCard extends StatelessWidget {
  const SkCard({super.key, required this.child, this.padding = const EdgeInsets.all(8)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(surfaceRadius),
        boxShadow: surfaceShadow,
      ),
      child: Material(
        color: c.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(surfaceRadius),
          side: BorderSide(color: c.line),
        ),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Janela com título, X para fechar, conteúdo com rolagem e botões no rodapé.
class SkDialog extends StatelessWidget {
  const SkDialog({
    super.key,
    required this.title,
    required this.child,
    this.actions = const [],
    this.leadingAction,
    this.width = 400,
    this.scroll = true,
    this.padding,
  });

  final String title;
  final Widget child;
  final List<Widget> actions;

  /// Botão no canto esquerdo do rodapé.
  final Widget? leadingAction;
  final double width;

  /// Falso quando o conteúdo já tem a própria rolagem.
  final bool scroll;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final format = formFactor(context);
    final content = Padding(
      padding: padding ?? const EdgeInsets.fromLTRB(24, 16, 24, 20),
      child: child,
    );
    return Dialog(
      insetPadding: format.isPhone ? const EdgeInsets.all(12) : const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width, minWidth: 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 6, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SkText.title,
                    ),
                  ),
                  SkIconButton(
                    icon: SkIcon.close,
                    tooltip: l.close,
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const Divider(),
            Flexible(child: scroll ? SingleChildScrollView(child: content) : content),
            if (actions.isNotEmpty || leadingAction != null) ...[
              const Divider(),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    if (leadingAction != null) leadingAction!,
                    const Spacer(),
                    for (final (i, action) in actions.indexed) ...[
                      if (i > 0) const SizedBox(width: 8),
                      action,
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Pergunta de sim ou não. Devolve verdadeiro só se a pessoa confirmar.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String body,
  required String confirm,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) {
      final scheme = Theme.of(context).colorScheme;
      return SkDialog(
        title: title,
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(confirm),
          ),
        ],
        child: Text(body),
      );
    },
  );
  return ok ?? false;
}

/// Pede um nome. Devolve nulo se a pessoa cancelar; em branco também, a não
/// ser com [allowEmpty].
Future<String?> promptNameDialog(
  BuildContext context, {
  required String title,
  required String initial,
  bool allowEmpty = false,
}) async {
  final name = await showDialog<String>(
    context: context,
    builder: (_) => _NameDialog(title: title, initial: initial),
  );
  return name == null || (name.isEmpty && !allowEmpty) ? null : name;
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, required this.initial});

  final String title;
  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _text = TextEditingController(text: widget.initial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: widget.initial.length);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() => Navigator.pop(context, _text.text.trim());

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return SkDialog(
      title: widget.title,
      actions: [
        OutlinedButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        FilledButton(onPressed: _submit, child: Text(l.save)),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SkLabel(l.nameLabel),
          TextField(controller: _text, autofocus: true, onSubmitted: (_) => _submit()),
        ],
      ),
    );
  }
}
