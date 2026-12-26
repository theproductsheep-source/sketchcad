import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Grupos mostrados na tela de atalhos.
enum ShortcutGroup { file, tools, edit, view, snap }

/// Ações do editor que podem ter atalhos de teclado.
enum AppAction {
  save(ShortcutGroup.file),
  saveAs(ShortcutGroup.file),
  exportFile(ShortcutGroup.file),
  toolSelect(ShortcutGroup.tools),
  toolLine(ShortcutGroup.tools),
  toolRect(ShortcutGroup.tools),
  toolCircle(ShortcutGroup.tools),
  toolArc(ShortcutGroup.tools),
  toolPolyline(ShortcutGroup.tools),
  toolBrush(ShortcutGroup.tools),
  toolPerspective(ShortcutGroup.tools),
  toolOffset(ShortcutGroup.tools),
  toolDimension(ShortcutGroup.tools),
  toolPan(ShortcutGroup.tools),
  toolMove(ShortcutGroup.tools),
  toolCopy(ShortcutGroup.tools),
  toolRotate(ShortcutGroup.tools),
  toolMirror(ShortcutGroup.tools),
  toolScale(ShortcutGroup.tools),
  dimAligned(ShortcutGroup.tools),
  dimHorizontal(ShortcutGroup.tools),
  dimVertical(ShortcutGroup.tools),
  dimRadius(ShortcutGroup.tools),
  dimDiameter(ShortcutGroup.tools),
  dimAngular(ShortcutGroup.tools),
  undo(ShortcutGroup.edit),
  redo(ShortcutGroup.edit),
  deleteSelection(ShortcutGroup.edit),
  selectAll(ShortcutGroup.edit),
  clearSelection(ShortcutGroup.edit),
  copyClipboard(ShortcutGroup.edit),
  paste(ShortcutGroup.edit),
  duplicate(ShortcutGroup.edit),
  vertexInsert(ShortcutGroup.edit),
  vertexRemove(ShortcutGroup.edit),
  zoomIn(ShortcutGroup.view),
  zoomOut(ShortcutGroup.view),
  fitView(ShortcutGroup.view),
  toggleRulers(ShortcutGroup.view),
  toggleShowGrid(ShortcutGroup.view),
  togglePerspective(ShortcutGroup.view),
  toggleLeftPanel(ShortcutGroup.view),
  toggleRightPanel(ShortcutGroup.view),
  toggleGrid(ShortcutGroup.snap),
  togglePoints(ShortcutGroup.snap),
  toggleOrtho(ShortcutGroup.snap),
  toggleEndpoint(ShortcutGroup.snap),
  toggleMidpoint(ShortcutGroup.snap),
  toggleCenter(ShortcutGroup.snap),
  toggleIntersection(ShortcutGroup.snap),
  snapOptions(ShortcutGroup.snap);

  const AppAction(this.group);

  final ShortcutGroup group;

  static AppAction? fromName(String name) {
    for (final a in AppAction.values) {
      if (a.name == name) return a;
    }
    return null;
  }
}

/// Uma combinação de teclas. `ctrl` vale para Ctrl e também para Cmd (macOS).
@immutable
class KeyCombo {
  const KeyCombo(this.key, {this.ctrl = false, this.shift = false, this.alt = false});

  final LogicalKeyboardKey key;
  final bool ctrl;
  final bool shift;
  final bool alt;

  static final _modifiers = <LogicalKeyboardKey>{
    LogicalKeyboardKey.control,
    LogicalKeyboardKey.controlLeft,
    LogicalKeyboardKey.controlRight,
    LogicalKeyboardKey.shift,
    LogicalKeyboardKey.shiftLeft,
    LogicalKeyboardKey.shiftRight,
    LogicalKeyboardKey.alt,
    LogicalKeyboardKey.altLeft,
    LogicalKeyboardKey.altRight,
    LogicalKeyboardKey.meta,
    LogicalKeyboardKey.metaLeft,
    LogicalKeyboardKey.metaRight,
    LogicalKeyboardKey.altGraph,
    LogicalKeyboardKey.capsLock,
    LogicalKeyboardKey.numLock,
    LogicalKeyboardKey.scrollLock,
    LogicalKeyboardKey.fn,
  };

  /// Combinação formada por [event] e pelos modificadores pressionados agora,
  /// ou null se a tecla for só um modificador.
  static KeyCombo? fromEvent(KeyEvent event) {
    final key = event.logicalKey;
    if (_modifiers.contains(key)) return null;
    final k = HardwareKeyboard.instance;
    return KeyCombo(
      key,
      ctrl: k.isControlPressed || k.isMetaPressed,
      shift: k.isShiftPressed,
      alt: k.isAltPressed,
    );
  }

  String serialize() => '${ctrl ? 'c' : ''}${shift ? 's' : ''}${alt ? 'a' : ''}:${key.keyId}';

  static KeyCombo? parse(String text) {
    final i = text.indexOf(':');
    if (i < 0) return null;
    final flags = text.substring(0, i);
    final id = int.tryParse(text.substring(i + 1));
    if (id == null) return null;
    final key = LogicalKeyboardKey.findKeyByKeyId(id) ?? LogicalKeyboardKey(id);
    return KeyCombo(
      key,
      ctrl: flags.contains('c'),
      shift: flags.contains('s'),
      alt: flags.contains('a'),
    );
  }

  /// Texto para mostrar ao usuário, por exemplo "Ctrl + Shift + Z".
  String get label {
    final parts = <String>[
      if (ctrl) 'Ctrl',
      if (shift) 'Shift',
      if (alt) 'Alt',
      _keyName(key),
    ];
    return parts.join(' + ');
  }

  static String _keyName(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.space) return 'Space';
    if (key == LogicalKeyboardKey.numpadAdd) return 'Num +';
    if (key == LogicalKeyboardKey.numpadSubtract) return 'Num −';
    final text = key.keyLabel;
    if (text.trim().isEmpty) return key.debugName ?? 'Key ${key.keyId}';
    return text.length == 1 ? text.toUpperCase() : text;
  }

  @override
  bool operator ==(Object other) =>
      other is KeyCombo &&
      other.key.keyId == key.keyId &&
      other.ctrl == ctrl &&
      other.shift == shift &&
      other.alt == alt;

  @override
  int get hashCode => Object.hash(key.keyId, ctrl, shift, alt);
}

/// Atalhos de teclado do editor, com os padrões e o que o usuário mudou.
class ShortcutsStore extends ChangeNotifier {
  ShortcutsStore(this._prefs) : _map = defaults();

  static const _storageKey = 'settings.shortcuts';

  final SharedPreferences _prefs;
  Map<AppAction, List<KeyCombo>> _map;

  static Map<AppAction, List<KeyCombo>> defaults() => {
        AppAction.save: const [KeyCombo(LogicalKeyboardKey.keyS, ctrl: true)],
        AppAction.saveAs: const [KeyCombo(LogicalKeyboardKey.keyS, ctrl: true, shift: true)],
        AppAction.exportFile: const [KeyCombo(LogicalKeyboardKey.keyE, ctrl: true)],
        AppAction.toolSelect: const [KeyCombo(LogicalKeyboardKey.keyV)],
        AppAction.toolLine: const [KeyCombo(LogicalKeyboardKey.keyL)],
        AppAction.toolRect: const [KeyCombo(LogicalKeyboardKey.keyR)],
        AppAction.toolCircle: const [KeyCombo(LogicalKeyboardKey.keyC)],
        AppAction.toolArc: const [KeyCombo(LogicalKeyboardKey.keyA)],
        AppAction.toolPolyline: const [KeyCombo(LogicalKeyboardKey.keyP)],
        AppAction.toolBrush: const [KeyCombo(LogicalKeyboardKey.keyB)],
        AppAction.toolPerspective: const [KeyCombo(LogicalKeyboardKey.keyP, shift: true)],
        AppAction.toolOffset: const [KeyCombo(LogicalKeyboardKey.keyO)],
        AppAction.toolDimension: const [KeyCombo(LogicalKeyboardKey.keyD)],
        AppAction.toolPan: const [KeyCombo(LogicalKeyboardKey.keyH)],
        AppAction.toolMove: const [KeyCombo(LogicalKeyboardKey.keyM)],
        AppAction.toolCopy: const [KeyCombo(LogicalKeyboardKey.keyC, shift: true)],
        AppAction.toolRotate: const [KeyCombo(LogicalKeyboardKey.keyR, shift: true)],
        AppAction.toolMirror: const [KeyCombo(LogicalKeyboardKey.keyM, shift: true)],
        AppAction.toolScale: const [KeyCombo(LogicalKeyboardKey.keyS)],
        AppAction.dimAligned: const [KeyCombo(LogicalKeyboardKey.digit1, alt: true)],
        AppAction.dimHorizontal: const [KeyCombo(LogicalKeyboardKey.digit2, alt: true)],
        AppAction.dimVertical: const [KeyCombo(LogicalKeyboardKey.digit3, alt: true)],
        AppAction.dimRadius: const [KeyCombo(LogicalKeyboardKey.digit4, alt: true)],
        AppAction.dimDiameter: const [KeyCombo(LogicalKeyboardKey.digit5, alt: true)],
        AppAction.dimAngular: const [KeyCombo(LogicalKeyboardKey.digit6, alt: true)],
        AppAction.undo: const [KeyCombo(LogicalKeyboardKey.keyZ, ctrl: true)],
        AppAction.redo: const [
          KeyCombo(LogicalKeyboardKey.keyZ, ctrl: true, shift: true),
          KeyCombo(LogicalKeyboardKey.keyY, ctrl: true),
        ],
        AppAction.deleteSelection: const [
          KeyCombo(LogicalKeyboardKey.delete),
          KeyCombo(LogicalKeyboardKey.backspace),
        ],
        AppAction.selectAll: const [KeyCombo(LogicalKeyboardKey.keyA, ctrl: true)],
        AppAction.clearSelection: const [KeyCombo(LogicalKeyboardKey.escape)],
        AppAction.copyClipboard: const [KeyCombo(LogicalKeyboardKey.keyC, ctrl: true)],
        AppAction.paste: const [KeyCombo(LogicalKeyboardKey.keyV, ctrl: true)],
        AppAction.duplicate: const [KeyCombo(LogicalKeyboardKey.keyD, ctrl: true)],
        AppAction.vertexInsert: const [KeyCombo(LogicalKeyboardKey.keyI)],
        AppAction.vertexRemove: const [KeyCombo(LogicalKeyboardKey.keyI, shift: true)],
        AppAction.zoomIn: const [
          KeyCombo(LogicalKeyboardKey.equal, ctrl: true),
          KeyCombo(LogicalKeyboardKey.numpadAdd),
        ],
        AppAction.zoomOut: const [
          KeyCombo(LogicalKeyboardKey.minus, ctrl: true),
          KeyCombo(LogicalKeyboardKey.numpadSubtract),
        ],
        AppAction.fitView: const [
          KeyCombo(LogicalKeyboardKey.keyF),
          KeyCombo(LogicalKeyboardKey.digit0, ctrl: true),
        ],
        AppAction.toggleRulers: const [KeyCombo(LogicalKeyboardKey.keyR, ctrl: true)],
        AppAction.toggleShowGrid: const [KeyCombo(LogicalKeyboardKey.f7)],
        AppAction.togglePerspective: const [KeyCombo(LogicalKeyboardKey.keyP, alt: true)],
        AppAction.toggleLeftPanel: const [KeyCombo(LogicalKeyboardKey.digit1, ctrl: true)],
        AppAction.toggleRightPanel: const [KeyCombo(LogicalKeyboardKey.digit2, ctrl: true)],
        AppAction.toggleGrid: const [KeyCombo(LogicalKeyboardKey.keyG)],
        AppAction.togglePoints: const [KeyCombo(LogicalKeyboardKey.f3)],
        AppAction.toggleOrtho: const [KeyCombo(LogicalKeyboardKey.f8)],
        AppAction.toggleEndpoint: const [KeyCombo(LogicalKeyboardKey.keyE, alt: true)],
        AppAction.toggleMidpoint: const [KeyCombo(LogicalKeyboardKey.keyM, alt: true)],
        AppAction.toggleCenter: const [KeyCombo(LogicalKeyboardKey.keyC, alt: true)],
        AppAction.toggleIntersection: const [KeyCombo(LogicalKeyboardKey.keyI, alt: true)],
        AppAction.snapOptions: const [KeyCombo(LogicalKeyboardKey.keyS, shift: true)],
      };

  /// Atalhos atuais de [action].
  List<KeyCombo> bindingsOf(AppAction action) =>
      List.unmodifiable(_map[action] ?? const <KeyCombo>[]);

  bool isDefault(AppAction action) =>
      listEquals(_map[action] ?? const <KeyCombo>[], defaults()[action] ?? const <KeyCombo>[]);

  bool get allDefault => AppAction.values.every(isDefault);

  /// Ação que usa [combo], ou null.
  AppAction? actionFor(KeyCombo combo) {
    for (final entry in _map.entries) {
      if (entry.value.contains(combo)) return entry.key;
    }
    return null;
  }

  /// Outra ação (que não [except]) que já usa [combo], ou null.
  AppAction? conflictFor(KeyCombo combo, {AppAction? except}) {
    final owner = actionFor(combo);
    return owner == except ? null : owner;
  }

  /// Adiciona [combo] a [action]. Se outra ação já o usa, só adiciona quando
  /// [replaceConflict] for verdadeiro (e o tira da outra). Devolve se adicionou.
  bool add(AppAction action, KeyCombo combo, {bool replaceConflict = false}) {
    final owner = conflictFor(combo, except: action);
    if (owner != null) {
      if (!replaceConflict) return false;
      _map[owner] = [for (final c in _map[owner]!) if (c != combo) c];
    }
    final list = _map[action] ?? [];
    if (!list.contains(combo)) _map[action] = [...list, combo];
    _save();
    notifyListeners();
    return true;
  }

  void remove(AppAction action, KeyCombo combo) {
    _map[action] = [for (final c in _map[action] ?? const <KeyCombo>[]) if (c != combo) c];
    _save();
    notifyListeners();
  }

  void resetAction(AppAction action) {
    _map[action] = List.of(defaults()[action] ?? const <KeyCombo>[]);
    _save();
    notifyListeners();
  }

  void resetAll() {
    _map = defaults();
    _save();
    notifyListeners();
  }

  void load() {
    final raw = _prefs.getString(_storageKey);
    if (raw == null) return;
    try {
      final data = (jsonDecode(raw) as Map).cast<String, dynamic>();
      final map = defaults();
      final saved = <AppAction>{};
      for (final entry in data.entries) {
        final action = AppAction.fromName(entry.key);
        if (action == null) continue;
        saved.add(action);
        map[action] = [
          for (final s in (entry.value as List).cast<String>())
            if (KeyCombo.parse(s) case final combo?) combo,
        ];
      }
      // Ações criadas depois do que está salvo: o padrão delas não toma uma
      // tecla que a pessoa já escolheu para outra ação.
      final taken = {for (final a in saved) ...map[a]!};
      for (final action in AppAction.values) {
        if (saved.contains(action)) continue;
        map[action] = [for (final c in map[action]!) if (!taken.contains(c)) c];
      }
      _map = map;
    } on Object {
      _map = defaults(); // dados corrompidos: volta ao padrão
    }
  }

  void _save() {
    if (allDefault) {
      _prefs.remove(_storageKey);
      return;
    }
    _prefs.setString(
      _storageKey,
      jsonEncode({
        for (final e in _map.entries) e.key.name: [for (final c in e.value) c.serialize()],
      }),
    );
  }
}
