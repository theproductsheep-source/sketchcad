import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../l10n/app_localizations.dart';
import 'adaptive.dart';
import 'controls.dart';
import 'sk_icons.dart';

/// Cores oferecidas na paleta (ARGB).
const swatchPalette = <int>[
  0xFF1F1F1E, // preto
  0xFF6B6B68, // cinza
  0xFFE5484D, // vermelho
  0xFFF76B15, // laranja
  0xFFFFB224, // âmbar
  0xFF30A46C, // verde
  0xFF12A594, // turquesa
  0xFF2F6FED, // azul
  0xFF8E4EC6, // roxo
  0xFFD6409F, // rosa
  0xFFECECEA, // branco
];

String colorToHex(int argb) => '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

/// Lê "#RRGGBB" ou "RRGGBB"; devolve a cor ARGB opaca ou null.
int? parseHexColor(String text) {
  var t = text.trim();
  if (t.startsWith('#')) t = t.substring(1);
  if (t.length != 6) return null;
  final v = int.tryParse(t, radix: 16);
  return v == null ? null : (0xFF000000 | v);
}

/// Paleta de cores: "automático" (cor da camada), cores prontas e uma cor
/// personalizada digitada em hexadecimal.
class ColorSwatches extends StatelessWidget {
  const ColorSwatches({
    super.key,
    required this.value,
    required this.onChanged,
    this.mixed = false,
    this.autoLabel,
  });

  /// Cor atual (ARGB); nulo significa "automático".
  final int? value;
  final ValueChanged<int?> onChanged;

  /// Vários objetos com cores diferentes: nada aparece marcado.
  final bool mixed;
  final String? autoLabel;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final isCustom = !mixed && value != null && !swatchPalette.contains(value);

    final touch = formFactor(context).touch;
    return Wrap(
      spacing: touch ? 0 : 6,
      runSpacing: touch ? 0 : 6,
      children: [
        ColorDot(
          tooltip: autoLabel ?? l.colorAuto,
          selected: !mixed && value == null,
          touch: touch,
          icon: SkIcon.colorNone,
          onTap: () => onChanged(null),
        ),
        for (final color in swatchPalette)
          ColorDot(
            tooltip: colorToHex(color),
            color: Color(color),
            selected: !mixed && value == color,
            touch: touch,
            onTap: () => onChanged(color),
          ),
        ColorDot(
          tooltip: l.colorCustom,
          color: isCustom ? Color(value!) : null,
          selected: isCustom,
          touch: touch,
          icon: isCustom ? null : SkIcon.colorCustom,
          onTap: () async {
            final picked = await showHexColorDialog(context, initial: value);
            if (picked != null) onChanged(picked);
          },
        ),
      ],
    );
  }
}

/// Uma cor (ou um ícone) num círculo; marcado, ganha um anel de destaque.
class ColorDot extends StatelessWidget {
  const ColorDot({
    super.key,
    required this.tooltip,
    required this.selected,
    required this.onTap,
    this.color,
    this.icon,
    this.touch = false,
  });

  final String tooltip;
  final bool selected;

  /// Nulo desliga.
  final VoidCallback? onTap;
  final Color? color;
  final SkIcon? icon;

  /// Alvo de 44 px em volta do círculo.
  final bool touch;

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    final dot = touch ? 28.0 : 20.0;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Opacity(
            opacity: onTap == null ? 0.4 : 1,
            child: SizedBox.square(
              dimension: touch ? 44 : 28,
              child: Center(
                child: Container(
                  width: dot,
                  height: dot,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                    border: Border.all(
                      color: selected ? c.accent : c.line,
                      width: selected ? 2 : 1,
                    ),
                  ),
                  child: icon == null ? null : SkIconView(icon!, size: dot - 2),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pede uma cor em hexadecimal. Devolve a cor ARGB ou null se cancelar.
Future<int?> showHexColorDialog(BuildContext context, {int? initial}) {
  final l = AppLocalizations.of(context)!;
  final controller = TextEditingController(text: initial == null ? '' : colorToHex(initial));
  return showDialog<int>(
    context: context,
    builder: (dialogContext) {
      String? error;
      return StatefulBuilder(
        builder: (context, setState) {
          void submit() {
            final parsed = parseHexColor(controller.text);
            if (parsed == null) {
              setState(() => error = l.colorInvalid);
            } else {
              Navigator.pop(dialogContext, parsed);
            }
          }

          return SkDialog(
            title: l.colorCustom,
            width: 340,
            actions: [
              OutlinedButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(l.cancel),
              ),
              FilledButton(onPressed: submit, child: Text(l.apply)),
            ],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SkLabel(l.colorHex),
                TextField(
                  controller: controller,
                  autofocus: true,
                  decoration: InputDecoration(hintText: '#2F6FED', errorText: error),
                  onSubmitted: (_) => submit(),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}
