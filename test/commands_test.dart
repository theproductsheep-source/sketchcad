import 'package:flutter_test/flutter_test.dart';
import 'package:sketchcad/core/commands.dart';

void main() {
  test('cada comando aparece uma vez na tabela', () {
    final ids = commandTable.map((d) => d.id).toList();
    expect(ids.toSet().length, ids.length);
    expect(ids.length, CommandId.values.length);
  });

  test('nenhum nome ou abreviação é repetido entre comandos', () {
    final seen = <String, CommandId>{};
    for (final def in commandTable) {
      for (final name in def.allNames) {
        expect(seen.containsKey(name), isFalse, reason: '"$name" repetido');
        seen[name] = def.id;
      }
    }
  });

  test('interpreta nome, abreviação, outros idiomas e argumentos', () {
    expect(parseCommand('line')!.def.id, CommandId.line);
    expect(parseCommand('  LINE ')!.def.id, CommandId.line);
    expect(parseCommand('l')!.def.id, CommandId.line);
    expect(parseCommand('linha')!.def.id, CommandId.line);
    expect(parseCommand('rectangulo')!.def.id, CommandId.rect);
    final offset = parseCommand('offset   20')!;
    expect(offset.def.id, CommandId.offset);
    expect(offset.args, ['20']);
    expect(parseCommand('arc c')!.args, ['c']);
    expect(parseCommand('nada'), isNull);
    expect(parseCommand('   '), isNull);
  });

  test('on/off como argumento', () {
    expect(parseCommand('grid off')!.onOff, isFalse);
    expect(parseCommand('grid on')!.onOff, isTrue);
    expect(parseCommand('grid')!.onOff, isNull);
    expect(parseCommand('grid talvez')!.onOff, isNull);
  });

  test('sugestões: exatos primeiro e vazio sem texto', () {
    expect(suggestCommands(''), isEmpty);
    expect(suggestCommands('ar').first.id, CommandId.arc);
    final lines = suggestCommands('li').map((d) => d.id);
    expect(lines, contains(CommandId.line));
    expect(suggestCommands('of').first.id, CommandId.offset);
    expect(suggestCommands('zzz'), isEmpty);
    expect(suggestCommands('d', limit: 3).length, lessThanOrEqualTo(3));
  });
}
