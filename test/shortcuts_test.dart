import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sketchcad/core/shortcuts.dart';

Future<ShortcutsStore> makeStore([Map<String, Object> initial = const {}]) async {
  SharedPreferences.setMockInitialValues(initial);
  final prefs = await SharedPreferences.getInstance();
  return ShortcutsStore(prefs)..load();
}

void main() {
  test('padrões: cada atalho pertence a uma única ação', () async {
    final store = await makeStore();
    final seen = <KeyCombo>{};
    for (final action in AppAction.values) {
      for (final combo in store.bindingsOf(action)) {
        expect(seen.add(combo), isTrue, reason: '${combo.label} repetido');
        expect(store.actionFor(combo), action);
      }
    }
    expect(store.allDefault, isTrue);
  });

  test('serializar e ler uma combinação', () {
    const combo = KeyCombo(LogicalKeyboardKey.keyZ, ctrl: true, shift: true);
    final back = KeyCombo.parse(combo.serialize());
    expect(back, combo);
    expect(combo.label, 'Ctrl + Shift + Z');
    expect(KeyCombo.parse('lixo'), isNull);
  });

  test('adicionar atalho livre e remover', () async {
    final store = await makeStore();
    const combo = KeyCombo(LogicalKeyboardKey.keyK, alt: true);
    expect(store.add(AppAction.toolLine, combo), isTrue);
    expect(store.actionFor(combo), AppAction.toolLine);
    expect(store.isDefault(AppAction.toolLine), isFalse);

    store.remove(AppAction.toolLine, combo);
    expect(store.actionFor(combo), isNull);
    expect(store.isDefault(AppAction.toolLine), isTrue);
  });

  test('conflito: só substitui quando pedido, e tira da outra ação', () async {
    final store = await makeStore();
    const lKey = KeyCombo(LogicalKeyboardKey.keyL); // padrão da linha
    expect(store.conflictFor(lKey, except: AppAction.toolRect), AppAction.toolLine);
    expect(store.conflictFor(lKey, except: AppAction.toolLine), isNull);

    expect(store.add(AppAction.toolRect, lKey), isFalse);
    expect(store.bindingsOf(AppAction.toolLine), contains(lKey));

    expect(store.add(AppAction.toolRect, lKey, replaceConflict: true), isTrue);
    expect(store.actionFor(lKey), AppAction.toolRect);
    expect(store.bindingsOf(AppAction.toolLine), isEmpty);
  });

  test('restaurar uma ação ou todas', () async {
    final store = await makeStore();
    store.remove(AppAction.undo, store.bindingsOf(AppAction.undo).first);
    store.add(AppAction.toolPan, const KeyCombo(LogicalKeyboardKey.space));
    expect(store.allDefault, isFalse);

    store.resetAction(AppAction.undo);
    expect(store.isDefault(AppAction.undo), isTrue);
    expect(store.allDefault, isFalse);

    store.resetAll();
    expect(store.allDefault, isTrue);
  });

  test('as mudanças ficam salvas no aparelho', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final first = ShortcutsStore(prefs)..load();
    const combo = KeyCombo(LogicalKeyboardKey.keyK, ctrl: true);
    first.add(AppAction.toolCircle, combo);

    final second = ShortcutsStore(prefs)..load();
    expect(second.actionFor(combo), AppAction.toolCircle);
    expect(second.bindingsOf(AppAction.toolCircle).length, 2);
  });

  test('dados corrompidos voltam ao padrão', () async {
    final store = await makeStore({'settings.shortcuts': 'não é json'});
    expect(store.allDefault, isTrue);
  });

  test('ação nova não toma a tecla que a pessoa já usa em outra', () async {
    const altE = KeyCombo(LogicalKeyboardKey.keyE, alt: true);
    final store = await makeStore({
      'settings.shortcuts': '{"toolLine":["${altE.serialize()}"]}',
    });
    expect(store.actionFor(altE), AppAction.toolLine);
    expect(store.bindingsOf(AppAction.toggleEndpoint), isEmpty);
    expect(store.bindingsOf(AppAction.toggleMidpoint), isNotEmpty);
  });
}
