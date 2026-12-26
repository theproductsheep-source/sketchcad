import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Ícones próprios do SketchCAD, em `assets/icons/` (traço de 1 px em 24 x 24).
///
/// O traço segue a cor do ícone, como um `Icon` comum. Para trocar um ícone,
/// substitua o SVG de mesmo nome.
enum SkIcon {
  add('add'),
  arc('arc'),
  arc3p('arc_3p'),
  arcCenter('arc_center'),
  autosave('autosave'),
  back('back'),
  brush('brush'),
  check('check'),
  chevronDown('chevron_down'),
  chevronRight('chevron_right'),
  circle('circle'),
  clipboardCopy('clipboard_copy'),
  close('close'),
  colorCustom('color_custom'),
  colorNone('color_none'),
  command('command'),
  commandsPage('commands_page'),
  copy('copy'),
  delete('delete'),
  dimAligned('dim_aligned'),
  dimAngular('dim_angular'),
  dimDiameter('dim_diameter'),
  dimension('dimension'),
  dimH('dim_h'),
  dimRadius('dim_radius'),
  dimV('dim_v'),
  duplicate('duplicate'),
  exportFile('export'),
  fit('fit'),
  help('help'),
  home('home'),
  importFile('import'),
  keepOriginal('keep_original'),
  language('language'),
  layerAdd('layer_add'),
  layerHide('layer_hide'),
  layerRemove('layer_remove'),
  layers('layers'),
  layerShow('layer_show'),
  line('line'),
  marquee('marquee'),
  mirror('mirror'),
  more('more'),
  move('move'),
  newDoc('new'),
  offset('offset'),
  open('open'),
  ortho('ortho'),
  pan('pan'),
  panelLeft('panel_left'),
  panelRight('panel_right'),
  paste('paste'),
  persp1('persp_1'),
  persp2('persp_2'),
  perspective('perspective'),
  pin('pin'),
  png('png'),
  polyline('polyline'),
  properties('properties'),
  rect('rect'),
  rectAngle('rect_angle'),
  redo('redo'),
  rename('rename'),
  reset('reset'),
  rotate('rotate'),
  ruler('ruler'),
  save('save'),
  saveas('saveas'),
  scale('scale'),
  search('search'),
  select('select'),
  settings('settings'),
  shortcuts('shortcuts'),
  snap('snap'),
  snapCenter('snap_center'),
  snapEnd('snap_end'),
  snapGrid('snap_grid'),
  snapInter('snap_inter'),
  snapMid('snap_mid'),
  snapOptions('snap_options'),
  snapPerp('snap_perp'),
  templateBlank('template_blank'),
  templateFree('template_free'),
  templatePart('template_part'),
  templatePlan('template_plan'),
  theme('theme'),
  tipKeyboard('tip_keyboard'),
  tipMouse('tip_mouse'),
  tipPen('tip_pen'),
  tipTouch('tip_touch'),
  undo('undo'),
  vertexAdd('vertex_add'),
  vertexRemove('vertex_remove'),
  warning('warning'),
  zoomIn('zoom_in'),
  zoomOut('zoom_out');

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
