import 'shortcuts.dart';
import 'text.dart';

/// Grupos da página de comandos.
enum CommandGroup { file, tools, draw, modify, dimension, view, snap }

/// Comandos que podem ser digitados na barra de comandos.
enum CommandId {
  save,
  saveAs,
  export,
  autosave,
  select,
  pan,
  line,
  rect,
  circle,
  arc,
  polyline,
  brush,
  perspective,
  offset,
  move,
  copy,
  rotate,
  mirror,
  scale,
  paste,
  duplicate,
  undo,
  redo,
  erase,
  selectAll,
  dim,
  dimH,
  dimV,
  dimR,
  dimD,
  dimA,
  zoomIn,
  zoomOut,
  fit,
  rulers,
  unit,
  grid,
  snap,
  endpoint,
  midpoint,
  center,
  intersection,
  ortho,
  help,
}

/// Definição de um comando: nome principal, abreviação, nomes extras
/// (português e espanhol), exemplo e o atalho de teclado correspondente.
class CommandDef {
  const CommandDef(
    this.id,
    this.group,
    this.name, {
    this.abbr,
    this.alt = const [],
    this.example,
    this.shortcut,
  });

  final CommandId id;
  final CommandGroup group;
  final String name;
  final String? abbr;
  final List<String> alt;
  final String? example;
  final AppAction? shortcut;

  Iterable<String> get allNames => [name, if (abbr != null) abbr!, ...alt];

  bool matches(String token) => allNames.any((n) => _fold(n) == token);
}

/// A tabela única de comandos: a barra de comandos e a página "Comandos"
/// leem dela.
const commandTable = <CommandDef>[
  CommandDef(CommandId.save, CommandGroup.file, 'save',
      abbr: 'sv', alt: ['salvar', 'guardar'], shortcut: AppAction.save),
  CommandDef(CommandId.saveAs, CommandGroup.file, 'saveas',
      alt: ['salvarcomo', 'guardarcomo'], shortcut: AppAction.saveAs),
  CommandDef(CommandId.export, CommandGroup.file, 'export',
      abbr: 'ex', alt: ['exportar'], example: 'export png', shortcut: AppAction.exportFile),
  CommandDef(CommandId.autosave, CommandGroup.file, 'autosave',
      abbr: 'as', alt: ['autosalvar', 'autoguardar'], example: 'autosave off'),
  CommandDef(CommandId.select, CommandGroup.tools, 'select',
      abbr: 'sel', alt: ['selecionar', 'seleccionar'], shortcut: AppAction.toolSelect),
  CommandDef(CommandId.pan, CommandGroup.tools, 'pan',
      alt: ['desplazar', 'vista'], shortcut: AppAction.toolPan),
  CommandDef(CommandId.line, CommandGroup.draw, 'line',
      abbr: 'l', alt: ['linha', 'linea'], shortcut: AppAction.toolLine),
  CommandDef(CommandId.rect, CommandGroup.draw, 'rect',
      abbr: 'rec', alt: ['rectangle', 'retangulo', 'rectangulo'], shortcut: AppAction.toolRect),
  CommandDef(CommandId.circle, CommandGroup.draw, 'circle',
      abbr: 'c', alt: ['circulo', 'círculo'], shortcut: AppAction.toolCircle),
  CommandDef(CommandId.arc, CommandGroup.draw, 'arc',
      abbr: 'ar', alt: ['arco'], example: 'arc  ·  arc c', shortcut: AppAction.toolArc),
  CommandDef(CommandId.polyline, CommandGroup.draw, 'polyline',
      abbr: 'pl', alt: ['polilinha', 'polilinea', 'polilínea'], shortcut: AppAction.toolPolyline),
  CommandDef(CommandId.brush, CommandGroup.draw, 'brush',
      abbr: 'b', alt: ['pincel', 'pinceau', 'free', 'livre'], example: 'brush 3', shortcut: AppAction.toolBrush),
  CommandDef(CommandId.perspective, CommandGroup.draw, 'persp',
      abbr: 'pg', alt: ['perspective', 'perspectiva'], example: 'persp 2', shortcut: AppAction.toolPerspective),
  CommandDef(CommandId.offset, CommandGroup.modify, 'offset',
      abbr: 'of', alt: ['deslocar', 'paralela', 'paralelo', 'desfase'],
      example: 'offset 20', shortcut: AppAction.toolOffset),
  CommandDef(CommandId.move, CommandGroup.modify, 'move',
      abbr: 'm', alt: ['mover'], example: 'move 1500', shortcut: AppAction.toolMove),
  CommandDef(CommandId.copy, CommandGroup.modify, 'copy',
      abbr: 'co', alt: ['copiar'], example: 'copy 500,-200', shortcut: AppAction.toolCopy),
  CommandDef(CommandId.rotate, CommandGroup.modify, 'rotate',
      abbr: 'ro', alt: ['girar', 'rotar'], example: 'rotate 45', shortcut: AppAction.toolRotate),
  CommandDef(CommandId.mirror, CommandGroup.modify, 'mirror',
      abbr: 'mi', alt: ['espelhar', 'simetria'], shortcut: AppAction.toolMirror),
  CommandDef(CommandId.scale, CommandGroup.modify, 'scale',
      abbr: 'sc', alt: ['escalar', 'escala'], example: 'scale 2', shortcut: AppAction.toolScale),
  CommandDef(CommandId.paste, CommandGroup.modify, 'paste',
      abbr: 'pa', alt: ['colar', 'pegar'], shortcut: AppAction.paste),
  CommandDef(CommandId.duplicate, CommandGroup.modify, 'duplicate',
      abbr: 'dup', alt: ['duplicar'], shortcut: AppAction.duplicate),
  CommandDef(CommandId.undo, CommandGroup.modify, 'undo',
      abbr: 'u', alt: ['desfazer', 'deshacer'], shortcut: AppAction.undo),
  CommandDef(CommandId.redo, CommandGroup.modify, 'redo',
      abbr: 'r', alt: ['refazer', 'rehacer'], shortcut: AppAction.redo),
  CommandDef(CommandId.erase, CommandGroup.modify, 'erase',
      abbr: 'e', alt: ['delete', 'apagar', 'borrar'], shortcut: AppAction.deleteSelection),
  CommandDef(CommandId.selectAll, CommandGroup.modify, 'selectall',
      abbr: 'all', alt: ['tudo', 'todo'], shortcut: AppAction.selectAll),
  CommandDef(CommandId.dim, CommandGroup.dimension, 'dim',
      abbr: 'd', alt: ['cota', 'acotar'], shortcut: AppAction.toolDimension),
  CommandDef(CommandId.dimH, CommandGroup.dimension, 'dimh',
      abbr: 'dh', alt: ['cotah'], shortcut: AppAction.dimHorizontal),
  CommandDef(CommandId.dimV, CommandGroup.dimension, 'dimv',
      abbr: 'dv', alt: ['cotav'], shortcut: AppAction.dimVertical),
  CommandDef(CommandId.dimR, CommandGroup.dimension, 'dimr',
      abbr: 'dr', alt: ['cotar'], shortcut: AppAction.dimRadius),
  CommandDef(CommandId.dimD, CommandGroup.dimension, 'dimd',
      abbr: 'dd', alt: ['cotad'], shortcut: AppAction.dimDiameter),
  CommandDef(CommandId.dimA, CommandGroup.dimension, 'dima',
      abbr: 'da', alt: ['cotaa'], shortcut: AppAction.dimAngular),
  CommandDef(CommandId.zoomIn, CommandGroup.view, 'zoomin',
      abbr: 'z+', alt: ['ampliar', 'acercar'], shortcut: AppAction.zoomIn),
  CommandDef(CommandId.zoomOut, CommandGroup.view, 'zoomout',
      abbr: 'z-', alt: ['reduzir', 'alejar'], shortcut: AppAction.zoomOut),
  CommandDef(CommandId.fit, CommandGroup.view, 'fit',
      abbr: 'zf', alt: ['ajustar', 'encaixar', 'encuadrar'], shortcut: AppAction.fitView),
  CommandDef(CommandId.rulers, CommandGroup.view, 'rulers',
      alt: ['reguas', 'réguas', 'reglas'], example: 'rulers off', shortcut: AppAction.toggleRulers),
  CommandDef(CommandId.unit, CommandGroup.view, 'unit',
      abbr: 'un', alt: ['unidade', 'unidad'], example: 'unit mm'),
  CommandDef(CommandId.grid, CommandGroup.snap, 'grid',
      abbr: 'g', alt: ['grade', 'rejilla'], example: 'grid off', shortcut: AppAction.toggleGrid),
  CommandDef(CommandId.snap, CommandGroup.snap, 'snap',
      abbr: 'sn', alt: ['pontos', 'puntos'], example: 'snap off', shortcut: AppAction.togglePoints),
  CommandDef(CommandId.endpoint, CommandGroup.snap, 'endpoint',
      abbr: 'end', alt: ['extremidades', 'extremos'], example: 'end off', shortcut: AppAction.toggleEndpoint),
  CommandDef(CommandId.midpoint, CommandGroup.snap, 'midpoint',
      abbr: 'mid', alt: ['medios', 'médios'], example: 'mid off', shortcut: AppAction.toggleMidpoint),
  CommandDef(CommandId.center, CommandGroup.snap, 'center',
      abbr: 'cen', alt: ['centros', 'centro'], example: 'cen off', shortcut: AppAction.toggleCenter),
  CommandDef(CommandId.intersection, CommandGroup.snap, 'intersection',
      abbr: 'int', alt: ['intersecoes', 'interseções', 'intersecciones'], example: 'int off', shortcut: AppAction.toggleIntersection),
  CommandDef(CommandId.ortho, CommandGroup.snap, 'ortho',
      abbr: 'or', alt: ['ortogonal'], example: 'ortho on', shortcut: AppAction.toggleOrtho),
  CommandDef(CommandId.help, CommandGroup.view, 'help', abbr: '?', alt: ['ajuda', 'ayuda', 'comandos']),
];

/// Resultado de interpretar o texto digitado.
class ParsedCommand {
  const ParsedCommand(this.def, this.args);

  final CommandDef def;

  /// Palavras depois do nome do comando, em minúsculas.
  final List<String> args;

  /// "on"/"off" digitado como argumento: true, false ou null (alternar).
  bool? get onOff {
    if (args.isEmpty) return null;
    return switch (args.first) {
      'on' || 'ligar' || 'encender' || '1' || 'sim' || 'si' || 'yes' => true,
      'off' || 'desligar' || 'apagar' || 'apagado' || '0' || 'nao' || 'não' || 'no' => false,
      _ => null,
    };
  }
}

String _fold(String s) => stripAccents(s.trim().toLowerCase());

/// Interpreta [input] ("line", "offset 20", "arc c"). Null se o primeiro
/// termo não for um comando conhecido.
ParsedCommand? parseCommand(String input) {
  final parts = _fold(input).split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return null;
  final token = parts.first;
  for (final def in commandTable) {
    if (def.matches(token)) return ParsedCommand(def, parts.sublist(1));
  }
  return null;
}

/// Comandos cujo nome (ou abreviação) começa com [prefix], os mais próximos
/// primeiro. Vazio se [prefix] for vazio.
List<CommandDef> suggestCommands(String prefix, {int limit = 6}) {
  final token = _fold(prefix).split(RegExp(r'\s+')).first;
  if (token.isEmpty) return const [];
  final exact = <CommandDef>[];
  final starts = <CommandDef>[];
  for (final def in commandTable) {
    if (def.matches(token)) {
      exact.add(def);
    } else if (def.allNames.any((n) => _fold(n).startsWith(token))) {
      starts.add(def);
    }
  }
  return [...exact, ...starts].take(limit).toList();
}
