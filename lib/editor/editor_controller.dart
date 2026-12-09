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

/// Tipo do ponto de captura sob o cursor (muda o desenho do indicador).
enum SnapKind { endpoint, midpoint, center, intersection }

/// Estado do desenho num instante, para desfazer e refazer.
class _Snapshot {
  _Snapshot(this.shapes, this.layers);

  final List<Shape> shapes;
  final List<Layer> layers;
}

/// Estado e regras do editor: ferramenta ativa, seleção, vista (zoom e
/// deslocamento), captura (snap), desenho em andamento e desfazer/refazer.
///
/// Não depende de widgets, então pode ser testado sozinho.
class EditorController extends ChangeNotifier {
  EditorController(this.document, {this.onChanged, this.onPrefsChanged});

  final SketchDocument document;

  /// Chamado quando o *conteúdo* do desenho muda (não em zoom/deslocamento).
  final VoidCallback? onChanged;

  /// Chamado quando uma opção de captura ou de exibição muda.
  final VoidCallback? onPrefsChanged;

  static const minScale = 0.002;
  static const maxScale = 80.0;
  static const _historyLimit = 200;

  /// Espaçamentos de grade oferecidos nas opções, em mm.
  static const gridSteps = <double>[1, 5, 10, 50, 100, 500, 1000];

  /// Distâncias de captura oferecidas nas opções, em pixels.
  static const snapRadii = <double>[8, 14, 20, 30];

  Tool _tool = Tool.select;
  Set<String> _selection = {};

  /// Camada onde os novos objetos são criados.
  int activeLayer = 0;

  // Opções de captura.
  bool snapGrid = true;
  bool snapEndpoint = true;
  bool snapMidpoint = true;
  bool snapCenter = true;
  bool snapIntersection = true;
  bool ortho = false;
  double snapRadiusPx = 14;

  /// Espaçamento fixo da grade em mm; nulo = automático conforme o zoom.
  double? customGridMm;

  bool showRulers = true;

  /// Posição da origem do desenho na tela (px) e escala (px por mm).
  Offset offset = const Offset(40, 40);
  double scale = 0.1;
  Size viewSize = Size.zero;

  /// Posição do cursor em mm (já com snap), para a barra de status.
  Vec2? cursor;

  /// Ponto de captura sob o cursor, para o indicador visual.
  Vec2? snapHit;
  SnapKind? snapKind;

  /// Objeto sendo desenhado (pré-visualização).
  Shape? draft;

  Vec2? _anchor;
  String _draftId = newId();

  final List<_Snapshot> _undoStack = [];
  final List<_Snapshot> _redoStack = [];
  _Snapshot? _moveSnapshot;
  bool _moved = false;

  // Arrasto de alça.
  String? _dragId;
  int? _dragHandle;
  LineShape? _dragOrigLine;
  String? _dragTailId;
  Set<String> _snapExclude = const {};

  // Caixa de seleção.
  Vec2? _marqueeStart;
  Vec2? _marqueeEnd;
  Set<String> _marqueeBase = {};

  Tool get tool => _tool;
  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;

  // ---------------------------------------------------------------- seleção

  Set<String> get selectedIds => Set.unmodifiable(_selection);
  String? get selectedId => _selection.isEmpty ? null : _selection.first;
  int get selectionCount => _selection.length;
  bool isSelected(String id) => _selection.contains(id);

  List<Shape> get selectedShapes =>
      document.shapes.where((s) => _selection.contains(s.id)).toList();

  /// O objeto selecionado, quando há exatamente um.
  Shape? get selected => _selection.length == 1 ? shapeById(_selection.first) : null;

  Shape? shapeById(String id) {
    for (final s in document.shapes) {
      if (s.id == id) return s;
    }
    return null;
  }

  void select(String? id) {
    _selection = id == null ? {} : {id};
    notifyListeners();
  }

  void toggleSelect(String id) {
    final next = Set.of(_selection);
    if (!next.remove(id)) next.add(id);
    _selection = next;
    notifyListeners();
  }

  void selectAll() {
    _selection = {for (final s in document.visibleShapes) s.id};
    notifyListeners();
  }

  void clearSelection() => select(null);

  // ------------------------------------------------------------ coordenadas

  Vec2 toWorld(Offset screen) =>
      Vec2((screen.dx - offset.dx) / scale, (screen.dy - offset.dy) / scale);

  Offset toScreen(Vec2 p) => Offset(offset.dx + p.x * scale, offset.dy + p.y * scale);

  /// Espaçamento automático da grade em mm: o menor valor "redondo"
  /// (1, 2, 5 × 10ⁿ) que ainda deixa as linhas a pelo menos 12 px.
  double get autoGridStepMm {
    final raw = 12 / scale;
    final base = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    for (final m in const [1.0, 2.0, 5.0, 10.0]) {
      if (m * base >= raw) return m * base;
    }
    return 10 * base;
  }

  /// Espaçamento usado na captura: o fixo escolhido ou o automático.
  double get gridStepMm => customGridMm ?? autoGridStepMm;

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

  void setActiveLayer(int layer) {
    if (layer < 0 || layer >= document.layerCount) return;
    activeLayer = layer;
    notifyListeners();
  }

  void _prefsChanged() {
    notifyListeners();
    onPrefsChanged?.call();
  }

  void toggleSnapGrid() {
    snapGrid = !snapGrid;
    _prefsChanged();
  }

  void toggleSnapEndpoint() {
    snapEndpoint = !snapEndpoint;
    _prefsChanged();
  }

  void toggleSnapMidpoint() {
    snapMidpoint = !snapMidpoint;
    _prefsChanged();
  }

  void toggleSnapCenter() {
    snapCenter = !snapCenter;
    _prefsChanged();
  }

  void toggleSnapIntersection() {
    snapIntersection = !snapIntersection;
    _prefsChanged();
  }

  void toggleOrtho() {
    ortho = !ortho;
    _prefsChanged();
  }

  void toggleRulers() {
    showRulers = !showRulers;
    _prefsChanged();
  }

  /// Algum tipo de captura em pontos de objetos está ligado.
  bool get snapPointsOn => snapEndpoint || snapMidpoint || snapCenter || snapIntersection;

  /// Liga ou desliga de uma vez todas as capturas em pontos de objetos.
  void toggleSnapPoints() {
    final on = !snapPointsOn;
    snapEndpoint = on;
    snapMidpoint = on;
    snapCenter = on;
    snapIntersection = on;
    _prefsChanged();
  }

  void setSnapRadius(double px) {
    snapRadiusPx = px;
    _prefsChanged();
  }

  void setGridStep(double? mm) {
    customGridMm = mm;
    _prefsChanged();
  }

  Map<String, Object> prefsToJson() => {
        'grid': snapGrid,
        'end': snapEndpoint,
        'mid': snapMidpoint,
        'ctr': snapCenter,
        'int': snapIntersection,
        'ortho': ortho,
        'radius': snapRadiusPx,
        'gridStep': customGridMm ?? 0,
        'rulers': showRulers,
      };

  void applyPrefs(Map<String, dynamic> m) {
    snapGrid = m['grid'] as bool? ?? snapGrid;
    snapEndpoint = m['end'] as bool? ?? snapEndpoint;
    snapMidpoint = m['mid'] as bool? ?? snapMidpoint;
    snapCenter = m['ctr'] as bool? ?? snapCenter;
    snapIntersection = m['int'] as bool? ?? snapIntersection;
    ortho = m['ortho'] as bool? ?? ortho;
    snapRadiusPx = (m['radius'] as num?)?.toDouble() ?? snapRadiusPx;
    final step = (m['gridStep'] as num?)?.toDouble() ?? 0;
    customGridMm = step > 0 ? step : null;
    showRulers = m['rulers'] as bool? ?? showRulers;
    notifyListeners();
  }

  void setUnit(LengthUnit unit) {
    if (unit == document.unit) return;
    document.unit = unit;
    _changed();
  }

  // ---------------------------------------------------------------- camadas

  void setLayerVisible(int layer, bool visible) {
    if (layer < 0 || layer >= document.layerCount) return;
    document.layers[layer].visible = visible;
    _dropHiddenSelection();
    _changed();
  }

  /// Cria uma camada, torna-a ativa e devolve o índice dela.
  int addLayer() {
    _pushUndo();
    activeLayer = document.addLayer();
    _changed();
    return activeLayer;
  }

  /// Exclui a camada [index] e os objetos dela. Falso se for a última.
  bool removeLayer(int index) {
    if (document.layerCount <= 1 || index < 0 || index >= document.layerCount) return false;
    _pushUndo();
    document.removeLayer(index);
    if (activeLayer == index) {
      activeLayer = math.min(index, document.layerCount - 1);
    } else if (activeLayer > index) {
      activeLayer -= 1;
    }
    _dropMissingSelection();
    _changed();
    return true;
  }

  void renameLayer(int index, String? name) {
    if (index < 0 || index >= document.layerCount) return;
    final clean = name?.trim();
    _pushUndo();
    document.layers[index].name = (clean == null || clean.isEmpty) ? null : clean;
    _changed();
  }

  void setLayerColor(int index, int? color) {
    if (index < 0 || index >= document.layerCount) return;
    _pushUndo();
    document.layers[index].color = color;
    _changed();
  }

  // ------------------------------------------------------------------ snap

  /// Aplica a captura a [world]: primeiro pontos de objetos, depois grade e,
  /// por fim, a restrição ortogonal em relação a [from].
  Vec2 snapPoint(Vec2 world, {Vec2? from}) {
    snapHit = null;
    snapKind = null;

    if (snapPointsOn) {
      final radius = snapRadiusPx / scale;
      var best = radius;
      Vec2? found;
      SnapKind? foundKind;

      void consider(Vec2 p, SnapKind kind) {
        final d = world.distanceTo(p);
        if (d < best) {
          best = d;
          found = p;
          foundKind = kind;
        }
      }

      final candidates = <Shape>[];
      for (final shape in document.visibleShapes) {
        if (_snapExclude.contains(shape.id)) continue;
        if (!shape.bounds.contains(world, radius)) continue;
        candidates.add(shape);
      }
      for (final shape in candidates) {
        if (snapEndpoint) {
          for (final p in shape.endpoints) {
            consider(p, SnapKind.endpoint);
          }
        }
        if (snapCenter) {
          for (final p in shape.centers) {
            consider(p, SnapKind.center);
          }
        }
        if (snapMidpoint) {
          for (final p in shape.midpoints) {
            consider(p, SnapKind.midpoint);
          }
        }
      }
      if (snapIntersection && candidates.length > 1 && candidates.length <= 40) {
        for (var i = 0; i < candidates.length; i++) {
          for (var j = i + 1; j < candidates.length; j++) {
            for (final p in shapeIntersections(candidates[i], candidates[j])) {
              consider(p, SnapKind.intersection);
            }
          }
        }
      }

      final hit = found;
      if (hit != null) {
        snapHit = hit;
        snapKind = foundKind;
        return hit;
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
      snapKind = null;
    } else if (_tool.isDrawing) {
      cursor = snapPoint(world);
    } else {
      cursor = world;
      snapHit = null;
      snapKind = null;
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

  /// Índice da alça do objeto selecionado sob [world], ou null. As alças só
  /// aparecem quando há exatamente um objeto selecionado.
  int? handleAt(Vec2 world) {
    final shape = selected;
    if (shape == null || !document.isLayerVisible(shape.layer)) return null;
    final handles = shape.handles;
    var best = 10 / scale;
    int? index;
    for (var i = 0; i < handles.length; i++) {
      final d = world.distanceTo(handles[i]);
      if (d < best) {
        best = d;
        index = i;
      }
    }
    return index;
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
    snapKind = null;
  }

  Shape? _build(Vec2 a, Vec2 b) => switch (_tool) {
        Tool.line => LineShape(id: _draftId, layer: activeLayer, a: a, b: b),
        Tool.rect => RectShape.fromCorners(id: _draftId, layer: activeLayer, p: a, q: b),
        Tool.circle =>
          CircleShape(id: _draftId, layer: activeLayer, center: a, radius: a.distanceTo(b)),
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
    _selection = {shape.id};
    _changed();
  }

  void deleteSelected() {
    if (_selection.isEmpty) return;
    _pushUndo();
    document.shapes = document.shapes.where((s) => !_selection.contains(s.id)).toList();
    _selection = {};
    _changed();
  }

  /// Substitui um objeto (mesmo id) por [updated], como um passo do histórico.
  void updateShape(Shape updated) {
    if (shapeById(updated.id) == null) return;
    _pushUndo();
    document.shapes = [for (final s in document.shapes) s.id == updated.id ? updated : s];
    _changed();
  }

  /// Registra o estado atual no histórico antes de uma edição contínua
  /// (por exemplo, arrastar o controle de espessura).
  void beginEdit() => _pushUndo();

  /// Altera o estilo de todos os objetos selecionados. Com [record] falso
  /// não cria um passo no histórico (use [beginEdit] antes).
  void setStyle({
    int? color,
    double? width,
    LineDash? dash,
    bool resetColor = false,
    bool resetWidth = false,
    bool record = true,
  }) {
    if (_selection.isEmpty) return;
    if (record) _pushUndo();
    document.shapes = [
      for (final s in document.shapes)
        if (_selection.contains(s.id))
          s.withStyle(s.style.copyWith(
            color: color,
            width: width,
            dash: dash,
            resetColor: resetColor,
            resetWidth: resetWidth,
          ))
        else
          s,
    ];
    _changed();
  }

  // ------------------------------------------------------- mover e editar

  /// Início de um arrasto de objetos: guarda o estado para o desfazer.
  void beginMove() {
    _moveSnapshot = _snapshot();
    _moved = false;
  }

  void moveSelected(Vec2 deltaMm) {
    if (_selection.isEmpty) return;
    _moved = true;
    document.shapes = [
      for (final s in document.shapes) _selection.contains(s.id) ? s.translated(deltaMm) : s,
    ];
    _changed();
  }

  /// Fim de um arrasto (de objetos ou de alça): grava um único passo no histórico.
  void endMove() {
    final snapshot = _moveSnapshot;
    if (_moved && snapshot != null) {
      _undoStack.add(snapshot);
      if (_undoStack.length > _historyLimit) _undoStack.removeAt(0);
      _redoStack.clear();
    }
    _moveSnapshot = null;
    _moved = false;
    _dragId = null;
    _dragHandle = null;
    _dragOrigLine = null;
    _dragTailId = null;
    _snapExclude = const {};
    snapHit = null;
    snapKind = null;
    notifyListeners();
  }

  /// Começa a arrastar a alça [index] do objeto selecionado. Na linha, a
  /// alça do meio (índice 2) divide a linha em duas, com um vértice novo.
  void beginHandleDrag(int index) {
    final shape = selected;
    if (shape == null) return;
    _moveSnapshot = _snapshot();
    _moved = false;
    _dragId = shape.id;
    _dragHandle = index;
    _dragTailId = null;
    _dragOrigLine = shape is LineShape ? shape : null;
    _snapExclude = {shape.id};
  }

  void dragHandle(Vec2 world) {
    final id = _dragId;
    final handle = _dragHandle;
    if (id == null || handle == null || shapeById(id) == null) return;

    final orig = _dragOrigLine;
    Vec2? from;
    if (orig != null) from = handle == 0 ? orig.b : orig.a;
    final p = snapPoint(world, from: from);
    cursor = p;
    _moved = true;

    if (orig != null && handle == 2) {
      final tailId = _dragTailId ??= newId();
      final head = orig.withPoints(orig.a, p);
      final tail = LineShape(id: tailId, layer: orig.layer, style: orig.style, a: p, b: orig.b);
      final list = <Shape>[];
      for (final s in document.shapes) {
        if (s.id == id) {
          list
            ..add(head)
            ..add(tail);
        } else if (s.id != tailId) {
          list.add(s);
        }
      }
      document.shapes = list;
      _selection = {id, tailId};
    } else {
      document.shapes = [
        for (final s in document.shapes) s.id == id ? s.moveHandle(handle, p) : s,
      ];
    }
    _changed();
  }

  // ------------------------------------------------------ caixa de seleção

  /// Caixa de seleção em andamento, em mm.
  BBox? get marqueeBox {
    final a = _marqueeStart;
    final b = _marqueeEnd;
    if (a == null || b == null) return null;
    return BBox(math.min(a.x, b.x), math.min(a.y, b.y), (a.x - b.x).abs(), (a.y - b.y).abs());
  }

  /// Arrastar da direita para a esquerda seleciona o que a caixa toca;
  /// da esquerda para a direita, só o que está inteiro dentro dela.
  bool get marqueeCrossing {
    final a = _marqueeStart;
    final b = _marqueeEnd;
    return a != null && b != null && b.x < a.x;
  }

  void startMarquee(Vec2 world, {bool additive = false}) {
    _marqueeStart = world;
    _marqueeEnd = world;
    _marqueeBase = additive ? Set.of(_selection) : {};
    _selection = Set.of(_marqueeBase);
    notifyListeners();
  }

  void updateMarquee(Vec2 world) {
    if (_marqueeStart == null) return;
    _marqueeEnd = world;
    final box = marqueeBox!;
    final crossing = marqueeCrossing;
    final hits = <String>{};
    for (final s in document.visibleShapes) {
      if (s.insideBox(box) || (crossing && s.touchesBox(box))) hits.add(s.id);
    }
    _selection = {..._marqueeBase, ...hits};
    notifyListeners();
  }

  void endMarquee() {
    _marqueeStart = null;
    _marqueeEnd = null;
    _marqueeBase = {};
    notifyListeners();
  }

  // ------------------------------------------------------ desfazer / refazer

  _Snapshot _snapshot() =>
      _Snapshot(List.of(document.shapes), [for (final l in document.layers) l.copy()]);

  /// Restaura um estado, mantendo a visibilidade atual das camadas quando
  /// a estrutura delas não mudou (ocultar uma camada não é desfeito).
  void _restore(_Snapshot snap) {
    final current = document.layers;
    final sameCount = current.length == snap.layers.length;
    document.shapes = List.of(snap.shapes);
    document.layers = [
      for (var i = 0; i < snap.layers.length; i++)
        snap.layers[i].copy()..visible = sameCount ? current[i].visible : snap.layers[i].visible,
    ];
    activeLayer = activeLayer.clamp(0, document.layerCount - 1).toInt();
    _dropMissingSelection();
  }

  void undo() {
    if (_undoStack.isEmpty) return;
    _redoStack.add(_snapshot());
    _restore(_undoStack.removeLast());
    _changed();
  }

  void redo() {
    if (_redoStack.isEmpty) return;
    _undoStack.add(_snapshot());
    _restore(_redoStack.removeLast());
    _changed();
  }

  void _pushUndo() {
    _undoStack.add(_snapshot());
    if (_undoStack.length > _historyLimit) _undoStack.removeAt(0);
    _redoStack.clear();
  }

  void _dropMissingSelection() {
    _selection = {
      for (final id in _selection)
        if (shapeById(id) != null) id,
    };
  }

  void _dropHiddenSelection() {
    _selection = {
      for (final id in _selection)
        if (shapeById(id) case final s? when document.isLayerVisible(s.layer)) id,
    };
  }

  void _changed() {
    notifyListeners();
    onChanged?.call();
  }
}
