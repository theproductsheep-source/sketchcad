import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../l10n/app_localizations.dart';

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
    final c = CadColors.of(context);
    final isCustom = !mixed && value != null && !swatchPalette.contains(value);

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        _Dot(
          tooltip: autoLabel ?? l.colorAuto,
          selected: !mixed && value == null,
          onTap: () => onChanged(null),
          child: Icon(Icons.format_color_reset_outlined, size: 14, color: c.muted),
        ),
        for (final color in swatchPalette)
          _Dot(
            tooltip: colorToHex(color),
            color: Color(color),
            selected: !mixed && value == color,
            onTap: () => onChanged(color),
          ),
        _Dot(
          tooltip: l.colorCustom,
          color: isCustom ? Color(value!) : null,
          selected: isCustom,
          onTap: () async {
            final picked = await showHexColorDialog(context, initial: value);
            if (picked != null) onChanged(picked);
          },
          child: isCustom ? null : Icon(Icons.add, size: 14, color: c.muted),
        ),
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({
    required this.tooltip,
    required this.selected,
    required this.onTap,
    this.color,
    this.child,
  });

  final String tooltip;
  final bool selected;
  final VoidCallback onTap;
  final Color? color;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final c = CadColors.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            border: Border.all(
              color: selected ? c.accent : c.line,
              width: selected ? 2.5 : 1,
            ),
          ),
          child: child,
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

          return AlertDialog(
            title: Text(l.colorCustom),
            content: TextField(
              controller: controller,
              autofocus: true,
              decoration: InputDecoration(
                labelText: l.colorHex,
                hintText: '#2F6FED',
                errorText: error,
              ),
              onSubmitted: (_) => submit(),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(l.cancel)),
              FilledButton(onPressed: submit, child: Text(l.apply)),
            ],
          );
        },
      );
    },
  );
}
