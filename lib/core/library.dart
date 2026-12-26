import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'document.dart';
import 'geometry.dart';
import 'units.dart';

/// Entrada da lista de desenhos recentes.
class RecentItem {
  RecentItem({
    required this.id,
    required this.name,
    required this.template,
    required this.unit,
    required this.modified,
    this.pinned = false,
    this.path,
  });

  final String id;
  String name;
  final TemplateKind template;
  LengthUnit unit;
  DateTime modified;
  bool pinned;

  /// Arquivo `.skcad` ligado a este desenho (só no desktop); nulo se o
  /// desenho vive apenas dentro do app.
  String? path;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'template': template.name,
        'unit': unit.name,
        'modified': modified.toIso8601String(),
        'pinned': pinned,
        if (path != null) 'path': path,
      };

  factory RecentItem.fromJson(Map<String, dynamic> json) => RecentItem(
        id: json['id'] as String,
        name: json['name'] as String,
        template: TemplateKind.fromName(json['template'] as String?),
        unit: LengthUnit.fromName(json['unit'] as String?),
        modified: DateTime.tryParse(json['modified'] as String? ?? '') ?? DateTime.now(),
        pinned: json['pinned'] as bool? ?? false,
        path: json['path'] as String?,
      );
}

/// Biblioteca de desenhos: lista de recentes e conteúdo de cada desenho.
///
/// Nesta primeira versão tudo fica em `shared_preferences`, o que basta para
/// desenhos pequenos. A próxima etapa troca por arquivos `.skcad` em disco
/// (a interface desta classe continua a mesma).
class LibraryController extends ChangeNotifier {
  LibraryController(this._prefs);

  final SharedPreferences _prefs;
  final List<RecentItem> _items = [];
  final Map<String, SketchDocument> _cache = {};

  static const _kItems = 'library.items';
  static String _docKey(String id) => 'doc.$id';

  /// Fixados primeiro; dentro de cada grupo, os mais recentes primeiro.
  List<RecentItem> get items {
    final sorted = List<RecentItem>.of(_items)
      ..sort((a, b) {
        if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
        return b.modified.compareTo(a.modified);
      });
    return List.unmodifiable(sorted);
  }

  int get count => _items.length;

  void load() {
    final raw = _prefs.getString(_kItems);
    _items.clear();
    if (raw == null) return;
    try {
      final list = jsonDecode(raw) as List;
      for (final e in list) {
        // Um item estragado não pode levar os outros junto.
        try {
          _items.add(RecentItem.fromJson((e as Map).cast<String, dynamic>()));
        } on Object {
          continue;
        }
      }
    } on Object {
      _items.clear();
    }
  }

  RecentItem? itemById(String id) {
    for (final i in _items) {
      if (i.id == id) return i;
    }
    return null;
  }

  SketchDocument createDocument({
    required String name,
    required TemplateKind template,
    required LengthUnit unit,
    required PageSize page,
  }) {
    final doc = SketchDocument(
      id: newId(),
      name: name,
      unit: unit,
      page: page,
      shapes: template.seedShapes(),
    );
    _items.add(RecentItem(
      id: doc.id,
      name: name,
      template: template,
      unit: unit,
      modified: DateTime.now(),
    ));
    _cache[doc.id] = doc;
    _writeDoc(doc);
    _writeItems();
    notifyListeners();
    return doc;
  }

  RecentItem? itemByPath(String path) {
    for (final i in _items) {
      if (i.path == path) return i;
    }
    return null;
  }

  /// Liga (ou desliga, com nulo) o desenho [id] a um arquivo em disco. Cada
  /// arquivo é de um desenho só: outro que usava o mesmo é desligado.
  void linkFile(String id, String? path) {
    final item = itemById(id);
    if (item == null || item.path == path) return;
    if (path != null) itemByPath(path)?.path = null;
    item.path = path;
    _writeItems();
    notifyListeners();
  }

  /// Traz para a biblioteca um desenho vindo de um arquivo. Se [path] já está
  /// ligado a um desenho da biblioteca, o conteúdo dele é substituído; senão
  /// nasce um desenho novo.
  SketchDocument importDocument(SketchDocument source, {String? path}) {
    final existing = path == null ? null : itemByPath(path);
    final id = existing?.id ?? newId();
    final doc = source.cloneAs(id);
    if (existing == null) {
      _items.add(RecentItem(
        id: id,
        name: doc.name,
        template: TemplateKind.blank,
        unit: doc.unit,
        modified: DateTime.now(),
        path: path,
      ));
    } else {
      existing
        ..name = doc.name
        ..unit = doc.unit
        ..modified = DateTime.now();
    }
    _cache[id] = doc;
    _writeDoc(doc);
    _writeItems();
    notifyListeners();
    return doc;
  }

  SketchDocument? loadDocument(String id) {
    final cached = _cache[id];
    if (cached != null) return cached;
    final raw = _prefs.getString(_docKey(id));
    if (raw == null) return null;
    try {
      final doc = SketchDocument.fromJson(
        (jsonDecode(raw) as Map).cast<String, dynamic>(),
      );
      _cache[id] = doc;
      return doc;
    } on Object {
      return null;
    }
  }

  /// Salva o conteúdo e atualiza nome, unidade e data na lista de recentes.
  ///
  /// Use `notify: false` ao salvar durante o descarte de um widget, quando
  /// avisar os ouvintes não é permitido.
  void saveDocument(SketchDocument doc, {bool notify = true}) {
    _cache[doc.id] = doc;
    _writeDoc(doc);
    final item = itemById(doc.id);
    if (item != null) {
      item
        ..name = doc.name
        ..unit = doc.unit
        ..modified = DateTime.now();
      _writeItems();
    }
    if (notify) notifyListeners();
  }

  void rename(String id, String name) {
    final item = itemById(id);
    if (item == null || name.trim().isEmpty) return;
    item.name = name.trim();
    final doc = loadDocument(id);
    if (doc != null) {
      doc.name = item.name;
      _writeDoc(doc);
    }
    _writeItems();
    notifyListeners();
  }

  SketchDocument? duplicate(String id, String newName) {
    final source = loadDocument(id);
    final item = itemById(id);
    if (source == null || item == null) return null;
    final json = (jsonDecode(jsonEncode(source.toJson())) as Map).cast<String, dynamic>();
    final copy = SketchDocument.fromJson(json
      ..['id'] = newId()
      ..['name'] = newName);
    _items.add(RecentItem(
      id: copy.id,
      name: newName,
      template: item.template,
      unit: copy.unit,
      modified: DateTime.now(),
    ));
    _cache[copy.id] = copy;
    _writeDoc(copy);
    _writeItems();
    notifyListeners();
    return copy;
  }

  void delete(String id) {
    _items.removeWhere((i) => i.id == id);
    _cache.remove(id);
    _prefs.remove(_docKey(id));
    _writeItems();
    notifyListeners();
  }

  void togglePin(String id) {
    final item = itemById(id);
    if (item == null) return;
    item.pinned = !item.pinned;
    _writeItems();
    notifyListeners();
  }

  void _writeDoc(SketchDocument doc) {
    _prefs.setString(_docKey(doc.id), jsonEncode(doc.toJson()));
  }

  void _writeItems() {
    _prefs.setString(_kItems, jsonEncode(_items.map((e) => e.toJson()).toList()));
  }
}
