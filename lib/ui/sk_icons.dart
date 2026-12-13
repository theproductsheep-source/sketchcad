import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Ícones próprios do SketchCAD (proposta provisória, em `assets/icons/`).
///
/// O traço segue a cor do ícone (como um `Icon` comum); os "nós" azuis são
/// parte do desenho. Para trocar um ícone, substitua o SVG de mesmo nome.
enum SkIcon {
  arc('arc'),
  autosave('autosave'),
  brush('brush'),
  circle('circle'),
  command('command'),
  commandsPage('commands_page'),
  delete('delete'),
  dimension('dimension'),
  exportFile('export'),
  fit('fit'),
  home('home'),
  importFile('import'),
  language('language'),
  layers('layers'),
  line('line'),
  marquee('marquee'),
  newDoc('new'),
  offset('offset'),
  open('open'),
  ortho('ortho'),
  pan('pan'),
  perspective('perspective'),
  png('png'),
  polyline('polyline'),
  properties('properties'),
  rect('rect'),
  redo('redo'),
  ruler('ruler'),
  save('save'),
  saveas('saveas'),
  select('select'),
  settings('settings'),
  shortcuts('shortcuts'),
  snap('snap'),
  snapCenter('snap_center'),
  snapEnd('snap_end'),
  snapGrid('snap_grid'),
  snapInter('snap_inter'),
  snapMid('snap_mid'),
  snapPerp('snap_perp'),
  theme('theme'),
  undo('undo');

  const SkIcon(this.file);

  final String file;

  String get asset => 'assets/icons/$file.svg';
}

/// Mostra um [SkIcon] herdando tamanho e cor do [IconTheme], como um `Icon`.
class SkIconView extends StatelessWidget {
  const SkIconView(this.icon, {super.key, this.size, this.color});

  final SkIcon icon;
  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final s = size ?? theme.size ?? 24;
    final c = color ?? theme.color ?? Theme.of(context).colorScheme.onSurface;
    return SvgPicture.asset(
      icon.asset,
      width: s,
      height: s,
      theme: SvgTheme(currentColor: c),
    );
  }
}
