import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

import 'package:flutter/foundation.dart';

import '../core/document.dart';
import '../core/geometry.dart';
import '../core/units.dart';

enum Tool {
  select,
  line,
  rect,
  circle,
  pan;

  bool get isDrawing => this == line || this == rect || this == circle;
}

/// Estado e regras do editor: ferramenta ativa, seleção, vista (zoom e
/// deslocamento), captura (snap), desenho em andamento e desfazer/refazer.
///
/// Não depende de widgets, então pode ser testado sozinho.
class EditorController extends ChangeNotifier {
  EditorController(this.document, {this.onChanged});

  final SketchDocument document;

  /// Chamado quando o *conteúdo* do desenho muda (não em zoom/deslocamento).
  final VoidCallback? onChanged;

  static const minScale = 0.002;
  static const maxScale = 80.0;
  static const _historyLimit = 200;

  Tool _tool = Tool.select;
  String? _selectedId;

  /// Camada onde os novos objetos são criados.
  int activeLayer = 0;

  bool snapGrid = true;
  bool snapEndpoint = true;
  bool ortho = false;

  /// Posição da origem do desenho na tela (px) e escala (px por mm).
  Offset offset = const Offset(40, 40);
  double scale = 0.1;
  Size viewSize = Size.zero;

  /// Posição do cursor em mm (já com snap), para a barra de status.
  Vec2? cursor;

  /// Ponto de captura sob o cursor, para o indicador visual.
  Vec2? snapHit;

  /// Objeto sendo desenhado (pré-visualização).
  Shape? draft;

  Vec2? _anchor;
  String _draftId = newId();

  final List<List<Shape>> _undoStack = [];
  final List<List<Shape>> _redoStack = [];
  List<Shape>? _moveSnapshot;
  bool _moved = false;

  Tool get tool => _tool;
  String? get selectedId => _selectedId;
  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;

  Shape? get selected {
    final id = _selectedId;
    if (id == null) return null;
    for (final s in document.shapes) {
      if (s.id == id) return s;
    }
    return null;
  }

  // ------------------------------------------------------------ coordenadas

  Vec2 toWorld(Offset screen) =>
      Vec2((screen.dx - offset.dx) / scale, (screen.dy - offset.dy) / scale);

  Offset toScreen(Vec2 p) => Offset(offset.dx + p.x * scale, offset.dy + p.y * scale);

  /// Espaçamento da grade em mm: o menor valor "redondo" (1, 2, 5 × 10ⁿ)
  /// que ainda deixa as linhas a pelo menos 12 px de distância.
  double get gridStepMm {
    final raw = 12 / scale;
    final base = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    for (final m in const [1.0, 2.0, 5.0, 10.0]) {
      if (m * base >= raw) return m * base;
    }
    return 10 * base;
  }

  // ------------------------------------------------------------------ vista

  void panBy(Offset delta) {
    offset += delta;
    notifyListeners();
  }

  /// Zoom mantendo fixo o ponto da tela em [focal].
  void zoomAt(Offset focal, double factor) {
    final target = (scale * factor).clamp(minScale, maxScale).toDouble();
    final applied = target / scale;
    offset = focal - (focal - offset) * applied;
    scale = target;
    notifyListeners();
  }

  void zoomBy(double factor) {
    final focal = Offset(viewSize.width / 2, viewSize.height / 2);
    zoomAt(focal, factor);
  }

  /// Enquadra o conteúdo (ou a folha, ou uma área padrão) na tela.
  void fit(Size size, {double padding = 48}) {
    viewSize = size;
    if (size.isEmpty) return;
    var box = document.contentBounds;
    final page = document.page.size;
    if (page != null) {
      final pageBox = BBox(0, 0, page.x, page.y);
      box = box == null ? pageBox : box.union(pageBox);
    }
    box ??= const BBox(0, 0, 6000, 4000);

    final w = math.max(box.width, 1.0);
    final h = math.max(box.height, 1.0);
    final availW = math.max(size.width - 2 * padding, 1.0);
    final availH = math.max(size.height - 2 * padding, 1.0);
    scale = math.min(availW / w, availH / h).clamp(minScale, maxScale).toDouble();
    offset = Offset(
      size.width / 2 - box.center.x * scale,
      size.height / 2 - box.center.y * scale,
    );
    notifyListeners();
  }

  // ------------------------------------------------------------ ferramentas

  void setTool(Tool tool) {
    if (tool == _tool) return;
    _tool = tool;
    _clearDraft();
    notifyListeners();
  }

  void select(String? id) {
    _selectedId = id;
    notifyListeners();
  }

  void setActiveLayer(int layer) {
    activeLayer = layer;
    notifyListeners();
  }

  void toggleSnapGrid() {
    snapGrid = !snapGrid;
    notifyListeners();
  }

  void toggleSnapEndpoint() {
    snapEndpoint = !snapEndpoint;
    notifyListeners();
  }

  void toggleOrtho() {
    ortho = !ortho;
    notifyListeners();
  }

  void setUnit(LengthUnit unit) {
    if (unit == document.unit) return;
    document.unit = unit;
    _changed();
  }

  void setLayerVisible(int layer, bool visible) {
    document.layerVisible[layer] = visible;
    final sel = selected;
    if (sel != null && !document.layerVisible[sel.layer]) _selectedId = null;
    _changed();
  }

  // ------------------------------------------------------------------ snap

  /// Aplica a captura a [world]: primeiro pontos de objetos, depois grade e,
  /// por fim, a restrição ortogonal em relação a [from].
  Vec2 snapPoint(Vec2 world, {Vec2? from}) {
    snapHit = null;

    if (snapEndpoint) {
      var best = 14 / scale;
      Vec2? found;
      for (final shape in document.visibleShapes) {
        for (final p in shape.snapPoints) {
          final d = world.distanceTo(p);
          if (d < best) {
            best = d;
            found = p;
          }
        }
      }
      if (found != null) {
        snapHit = found;
        return found;
      }
    }

    var p = world;
    if (snapGrid) {
      final step = gridStepMm;
      p = Vec2((p.x / step).roundToDouble() * step, (p.y / step).roundToDouble() * step);
    }
    if (ortho && from != null) {
      final dx = (p.x - from.x).abs();
      final dy = (p.y - from.y).abs();
      p = dx >= dy ? Vec2(p.x, from.y) : Vec2(from.x, p.y);
    }
    return p;
  }

  /// Atualiza a posição do cursor (mouse passando sobre o canvas).
  void setCursor(Vec2? world) {
    if (draft != null) return; // durante o desenho, quem atualiza é updateDraw
    if (world == null) {
      cursor = null;
      snapHit = null;
    } else if (_tool.isDrawing) {
      cursor = snapPoint(world);
    } else {
      cursor = world;
      snapHit = null;
    }
    notifyListeners();
  }

  /// Objeto visível sob [world], do mais recente para o mais antigo.
  Shape? hitAt(Vec2 world) {
    final tolerance = 8 / scale;
    final list = document.visibleShapes.toList();
    for (var i = list.length - 1; i >= 0; i--) {
      if (list[i].hitTest(world, tolerance)) return list[i];
    }
    return null;
  }

  // ---------------------------------------------------------------- desenho

  void startDraw(Vec2 world) {
    if (!_tool.isDrawing) return;
    final start = snapPoint(world);
    _anchor = start;
    _draftId = newId();
    cursor = start;
    draft = _build(start, start);
    notifyListeners();
  }

  void updateDraw(Vec2 world) {
    final anchor = _anchor;
    if (anchor == null) return;
    final p = snapPoint(world, from: anchor);
    cursor = p;
    draft = _build(anchor, p);
    notifyListeners();
  }

  void endDraw() {
    final shape = draft;
    final ok = shape != null && _isMeaningful(shape);
    _clearDraft();
    if (ok) {
      addShape(shape);
    } else {
      notifyListeners();
    }
  }

  void cancelDraw() {
    _clearDraft();
    notifyListeners();
  }

  void _clearDraft() {
    draft = null;
    _anchor = null;
    snapHit = null;
  }

  Shape? _build(Vec2 a, Vec2 b) => switch (_tool) {
        Tool.line => LineShape(id: _draftId, layer: activeLayer, a: a, b: b),
        Tool.rect => RectShape.fromCorners(id: _draftId, layer: activeLayer, p: a, q: b),
        Tool.circle => CircleShape(id: _draftId, layer: activeLayer, center: a, radius: a.distanceTo(b)),
        Tool.select || Tool.pan => null,
      };

  bool _isMeaningful(Shape shape) {
    final minSize = 2 / scale; // 2 px
    return switch (shape) {
      LineShape s => s.length > minSize,
      RectShape s => s.width > minSize && s.height > minSize,
      CircleShape s => s.radius > minSize,
    };
  }

  // -------------------------------------------------------------- conteúdo

  void addShape(Shape shape) {
    _pushUndo();
    document.shapes = [...document.shapes, shape];
    _selectedId = shape.id;
    _changed();
  }

  void deleteSelected() {
    final id = _selectedId;
    if (id == null) return;
    _pushUndo();
    document.shapes = document.shapes.where((s) => s.id != id).toList();
    _selectedId = null;
    _changed();
  }

  /// Início de um arrasto de objeto: guarda o estado para o desfazer.
  void beginMove() {
    _moveSnapshot = List.of(document.shapes);
    _moved = false;
  }

  void moveSelected(Vec2 deltaMm) {
    final id = _selectedId;
    if (id == null) return;
    _moved = true;
    document.shapes = [
      for (final s in document.shapes) s.id == id ? s.translated(deltaMm) : s,
    ];
    _changed();
  }

  void endMove() {
    final snapshot = _moveSnapshot;
    if (_moved && snapshot != null) {
      _undoStack.add(snapshot);
      _redoStack.clear();
    }
    _moveSnapshot = null;
    _moved = false;
    notifyListeners();
  }

  // ------------------------------------------------------ desfazer / refazer

  void undo() {
    if (_undoStack.isEmpty) return;
    _redoStack.add(List.of(document.shapes));
    document.shapes = _undoStack.removeLast();
    _dropMissingSelection();
    _changed();
  }

  void redo() {
    if (_redoStack.isEmpty) return;
    _undoStack.add(List.of(document.shapes));
    document.shapes = _redoStack.removeLast();
    _dropMissingSelection();
    _changed();
  }

  void _pushUndo() {
    _undoStack.add(List.of(document.shapes));
    if (_undoStack.length > _historyLimit) _undoStack.removeAt(0);
    _redoStack.clear();
  }

  void _dropMissingSelection() {
    if (_selectedId != null && selected == null) _selectedId = null;
  }

  void _changed() {
    notifyListeners();
    onChanged?.call();
  }
}
