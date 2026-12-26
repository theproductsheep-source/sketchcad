import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

import 'package:flutter/foundation.dart';

import '../core/commands.dart';
import '../core/document.dart';
import '../core/freehand.dart';
import '../core/geometry.dart';
import '../core/offset.dart';
import '../core/perspective.dart';
import '../core/units.dart';

enum Tool {
  select,
  line,
  rect,
  circle,
  arc,
  polyline,
  brush,
  offset,
  dim,
  perspective,
  pan,
  move,
  copy,
  rotate,
  mirror,
  scale,

  /// Colar o que foi copiado (Ctrl+V): o colado acompanha o cursor até o clique.
  paste;

  /// Ferramentas que desenham por cliques ou arrastando (pressionar, arrastar, soltar).
  bool get isDrawing => this == line || this == rect || this == circle;

  /// Ferramentas que criam objetos com o estilo escolhido antes de desenhar.
  bool get createsShape =>
      isDrawing || this == arc || this == polyline || this == brush || this == dim;

  /// Ferramentas que modificam a seleção a partir de um ponto base.
  bool get isTransform =>
      this == move || this == copy || this == rotate || this == mirror || this == scale;

  /// Ferramentas que funcionam por cliques sucessivos.
  bool get isClickTool =>
      isDrawing ||
      this == arc ||
      this == polyline ||
      this == offset ||
      this == dim ||
      isTransform ||
      this == paste;

  /// Ferramentas que mostram o indicador de captura.
  bool get usesSnap => isClickTool;
}

/// Avisos curtos mostrados ao usuário (a tela traduz cada código).
enum Notice {
  unknownCommand,
  offsetUnsupported,
  offsetTooSmall,
  offsetInvalid,
  dimNeedsCircle,
  dimNeedsLine,
  dimParallel,
  arcCollinear,
  polylineTooShort,
  nothingSelected,
  badValue,
  copied,
}

/// O que a ferramenta por cliques espera do usuário agora.
enum ToolHint {
  none,
  lineStart,
  lineNext,
  rectFrom,
  rectTo,
  circleCenter,
  circleRadius,
  arcStart,
  arcThrough,
  arcEnd,
  arcCenter,
  arcFrom,
  arcTo,
  polyNext,
  offsetPick,
  offsetSide,
  dimFirst,
  dimSecond,
  dimPlace,
  dimPickCircle,
  dimPlaceText,
  dimPickLine1,
  dimPickLine2,
  dimPlaceArc,
  xfPick,
  xfBase,
  xfMoveTo,
  xfRotate,
  xfScale,
  xfMirrorFrom,
  xfMirrorTo,
  pastePlace,
}

enum CommandResult { ok, empty, unknown }

/// Comandos de arquivo, tratados pela tela do editor (que fala com o disco).
enum FileCommand { save, saveAs, export, autosave }

/// Recebe um comando de arquivo, os argumentos e o "on/off" digitado (ou nulo).
typedef FileCommandHandler = void Function(FileCommand command, List<String> args, bool? onOff);

/// Tipo do ponto de captura sob o cursor (muda o desenho do indicador).
enum SnapKind { endpoint, midpoint, center, intersection, perspective }

/// Estado do desenho num instante, para desfazer e refazer.
class _Snapshot {
  _Snapshot(this.shapes, this.layers, this.perspective);

  final List<Shape> shapes;
  final List<Layer> layers;
  final PerspectiveGrid? perspective;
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

  /// Captura os cruzamentos da grade de perspectiva.
  bool snapPerspective = true;
  double snapRadiusPx = 14;

  /// Espaçamento fixo da grade em mm; nulo = automático conforme o zoom.
  double? customGridMm;

  bool showRulers = true;

  /// Mostra as linhas da grade. A captura na grade ([snapGrid]) é separada.
  bool showGrid = true;

  /// Painéis fixos do computador: camadas e desenhos, e propriedades.
  bool showLeftPanel = true;
  bool showRightPanel = true;

  /// Distância (px) para pegar uma alça; maior nas telas de toque.
  double handleRadiusPx = 10;

  /// Posição da origem do desenho na tela (px) e escala (px por mm).
  Offset offset = const Offset(40, 40);
  double scale = 0.1;
  Size viewSize = Size.zero;

  /// Escala do último enquadramento, que vale 100 % no indicador de zoom.
  double _fitScale = 0.1;

  /// Zoom em relação ao desenho inteiro na tela.
  double get zoomPercent => scale / _fitScale * 100;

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

  // Ferramentas por cliques (linha, retângulo, círculo, arco, polilinha, offset, cota).
  final List<Vec2> _pts = [];

  /// Trechos já criados na sequência de linhas em andamento: um a menos que [_pts].
  final List<String> _chainIds = [];
  Shape? _pickShape;
  Segment? _segA;
  Segment? _segB;
  Vec2? _clickA;
  Vec2? _clickB;
  DateTime? _lastClickAt;

  /// Arco por centro, início e fim (em vez de por 3 pontos).
  bool arcByCenter = false;

  /// Tipo de cota criado pela ferramenta de cotas.
  DimKind dimKind = DimKind.aligned;

  /// Distância do offset, em mm.
  double offsetDistanceMm = 10;

  /// Último aviso e o texto que o acompanha (por exemplo, o comando errado).
  Notice? notice;
  String? noticeArg;

  /// Por que o offset em pré-visualização não pôde ser feito (ou null).
  OffsetError? offsetError;

  /// Barra de comandos aberta.
  bool commandBarOpen = false;

  /// Chamado pelo comando `help` para abrir a página de comandos.
  VoidCallback? onHelp;

  /// Chamado pelos comandos `save`, `saveas`, `export` e `autosave`.
  FileCommandHandler? onFileCommand;

  // Vértice selecionado de uma polilinha (para apagar só ele).
  String? _vertexShapeId;
  int? _vertexIndex;

  // Arrasto de alça.
  String? _dragId;
  int? _dragHandle;
  Shape? _dragOrig;
  LineShape? _dragOrigLine;
  String? _dragTailId;
  Set<String> _snapExclude = const {};

  // Mover, copiar, girar, espelhar e escalar.
  Vec2? _xfBase;

  /// Onde o cursor estava ao sair do desenho: a distância digitada na linha de
  /// comando segue essa direção.
  Vec2? _xfCursor;
  bool _xfPicking = false;
  String? _xfPendingValue;
  List<Shape> _clipboard = const [];

  /// Mantém o original e cria uma cópia transformada (opção "cópia").
  bool keepOriginal = false;

  /// Prévia da modificação em andamento (a seleção já transformada).
  List<Shape> transformPreview = const [];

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
    _vertexIndex = null;
    notifyListeners();
  }

  void toggleSelect(String id) {
    final next = Set.of(_selection);
    if (!next.remove(id)) next.add(id);
    _selection = next;
    _vertexIndex = null;
    notifyListeners();
  }

  void selectAll() {
    _selection = {for (final s in document.visibleShapes) s.id};
    _vertexIndex = null;
    notifyListeners();
  }

  /// Vértice selecionado da polilinha selecionada, ou null.
  int? get selectedVertex {
    final shape = selected;
    final index = _vertexIndex;
    if (shape is PolylineShape &&
        index != null &&
        shape.id == _vertexShapeId &&
        index < shape.vertexCount) {
      return index;
    }
    return null;
  }

  /// Toque numa alça (sem arrastar): seleciona o vértice da polilinha.
  void tapHandle(int index) {
    final shape = selected;
    if (shape is PolylineShape && index < shape.vertexCount) {
      _vertexShapeId = shape.id;
      _vertexIndex = index;
      notifyListeners();
    }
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
    _fitScale = scale;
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
    notice = null;
    // Quem vai desenhar escolhe o estilo do próximo objeto, não o do anterior.
    if (tool.createsShape) _selection = {};
    if (tool.isTransform) {
      // Sem nada selecionado, a ferramenta pede a seleção primeiro.
      _xfPicking = _selection.isEmpty;
      keepOriginal = tool == Tool.mirror;
    }
    if (tool == Tool.perspective) {
      showPerspective();
      return;
    }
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

  void toggleShowGrid() {
    showGrid = !showGrid;
    _prefsChanged();
  }

  void toggleLeftPanel() {
    showLeftPanel = !showLeftPanel;
    _prefsChanged();
  }

  void toggleRightPanel() {
    showRightPanel = !showRightPanel;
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
        'showGrid': showGrid,
        'leftPanel': showLeftPanel,
        'rightPanel': showRightPanel,
        'brushW': brushWidthPx,
        'brushS': brushSmoothing,
        'brushP': brushPressure,
        'perspSnap': snapPerspective,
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
    showGrid = m['showGrid'] as bool? ?? showGrid;
    showLeftPanel = m['leftPanel'] as bool? ?? showLeftPanel;
    showRightPanel = m['rightPanel'] as bool? ?? showRightPanel;
    brushWidthPx = ((m['brushW'] as num?)?.toDouble() ?? brushWidthPx).clamp(0.5, 30).toDouble();
    brushSmoothing = ((m['brushS'] as num?)?.toInt() ?? brushSmoothing).clamp(0, 3).toInt();
    brushPressure = m['brushP'] as bool? ?? brushPressure;
    snapPerspective = m['perspSnap'] as bool? ?? snapPerspective;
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
    // O que está copiado acompanha as camadas que mudaram de posição.
    _clipboard = [
      for (final s in _clipboard)
        s.layer == index ? s.onLayer(activeLayer) : (s.layer > index ? s.onLayer(s.layer - 1) : s),
    ];
    _dropMissingSelection();
    _dropStalePending();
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

  /// Camada dos objetos selecionados; nula se estiverem em camadas
  /// diferentes. Sem seleção, é a camada ativa.
  int? get currentLayer {
    if (_selection.isEmpty) return activeLayer;
    final layers = {for (final s in selectedShapes) s.layer};
    return layers.length == 1 ? layers.first : null;
  }

  /// Passa os objetos selecionados para a camada [index]; sem seleção,
  /// torna a camada ativa.
  void setCurrentLayer(int index) {
    if (index < 0 || index >= document.layerCount) return;
    if (_selection.isEmpty) {
      setActiveLayer(index);
      return;
    }
    if (currentLayer == index) return;
    _pushUndo();
    document.shapes = [
      for (final s in document.shapes) _selection.contains(s.id) ? s.onLayer(index) : s,
    ];
    _dropHiddenSelection();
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
        if (_snapExclude.contains(shape.id) || shape is DimensionShape) continue;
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
      final grid = document.perspective;
      if (grid != null && grid.visible && snapPerspective) {
        if (!identical(_nodesFor, grid)) {
          _nodesFor = grid;
          _nodes = grid.nodes();
        }
        for (final n in _nodes) {
          consider(n, SnapKind.perspective);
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
    final lockGrid = document.perspective;
    if (lockGrid != null && lockGrid.visible && lockGrid.lockDirections && from != null) {
      p = lockGrid.lockTo(from, p);
    } else if (ortho && from != null) {
      final dx = (p.x - from.x).abs();
      final dy = (p.y - from.y).abs();
      p = dx >= dy ? Vec2(p.x, from.y) : Vec2(from.x, p.y);
    }
    return p;
  }

  /// Atualiza a posição do cursor (mouse passando sobre o canvas).
  void setCursor(Vec2? world) {
    if (_anchor != null || _brushing) return; // durante o desenho, quem atualiza é updateDraw
    if (world == null) {
      _xfCursor = cursor ?? _xfCursor;
      cursor = null;
      snapHit = null;
      snapKind = null;
      if (_tool.isClickTool) draft = null;
    } else if (_tool == Tool.offset) {
      cursor = world;
      snapHit = null;
      snapKind = null;
      _updatePreview();
    } else if (_tool.isTransform && _xfPicking) {
      cursor = world;
      snapHit = null;
      snapKind = null;
    } else if (_tool.isTransform || _tool == Tool.paste) {
      cursor = snapPoint(world, from: _xfBase);
      _updatePreview();
    } else if (_tool.usesSnap) {
      cursor = snapPoint(world, from: _clickFrom);
      _updatePreview();
    } else {
      cursor = world;
      snapHit = null;
      snapKind = null;
    }
    notifyListeners();
  }

  /// Objeto visível sob [world], do mais recente para o mais antigo.
  ///
  /// A cota é um objeto independente, mas as linhas de chamada dela encostam
  /// no objeto medido. Por isso, onde uma cota e outro objeto se sobrepõem,
  /// vence o outro objeto; a cota só ganha quando o clique cai no texto dela
  /// ou num trecho onde não há mais nada.
  Shape? hitAt(Vec2 world) {
    final tolerance = 8 / scale;
    final list = document.visibleShapes.toList();
    DimensionShape? dim;
    for (var i = list.length - 1; i >= 0; i--) {
      final shape = list[i];
      if (!shape.hitTest(world, tolerance)) continue;
      if (shape is! DimensionShape) return shape;
      if (world.distanceTo(shape.geometry.textAt) <= tolerance * 3) return shape;
      dim ??= shape;
    }
    return dim;
  }

  /// Índice da alça do objeto selecionado sob [world], ou null. As alças só
  /// aparecem quando há exatamente um objeto selecionado.
  int? handleAt(Vec2 world) {
    final shape = selected;
    if (shape == null || !document.isLayerVisible(shape.layer)) return null;
    final handles = shape.handles;
    var best = handleRadiusPx / scale;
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
    final p = snapPoint(world, from: _tool == Tool.rect ? null : anchor);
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
    _brushing = false;
    _brushPts = [];
    _brushPr = null;
    _anchor = null;
    snapHit = null;
    snapKind = null;
    _clearPending();
  }

  void _clearPending() {
    _pts.clear();
    _chainIds.clear();
    _pickShape = null;
    _segA = null;
    _segB = null;
    _clickA = null;
    _clickB = null;
    _lastClickAt = null;
    offsetError = null;
    _xfBase = null;
    _xfCursor = null;
    _xfPendingValue = null;
    transformPreview = const [];
    if (_tool.isClickTool) draft = null;
  }

  Shape? _build(Vec2 a, Vec2 b) => switch (_tool) {
        Tool.line => LineShape(
            id: _draftId, layer: activeLayer, style: nextStyle, a: a, b: b),
        Tool.rect => RectShape.fromCorners(
            id: _draftId, layer: activeLayer, style: nextStyle, p: a, q: b),
        Tool.circle =>
          CircleShape(
            id: _draftId,
            layer: activeLayer,
            style: nextStyle,
            center: a,
            radius: a.distanceTo(b),
          ),
        _ => null,
      };

  bool _isMeaningful(Shape shape) {
    final minSize = 2 / scale; // 2 px
    return switch (shape) {
      LineShape s => s.length > minSize,
      RectShape s => s.width > minSize && s.height > minSize,
      CircleShape s => s.radius > minSize,
      _ => true,
    };
  }

  // ------------------------------------------- ferramentas por cliques

  /// Pontos já clicados na operação em andamento (linha, arco, polilinha, cota).
  List<Vec2> get pendingPoints => List.unmodifiable(_pts);

  /// Objeto escolhido na operação em andamento (offset, cota de raio).
  Shape? get pickedShape => _pickShape;

  /// Há uma operação por cliques começada e ainda não concluída.
  bool get hasPending =>
      _pts.isNotEmpty ||
      _pickShape != null ||
      _segA != null ||
      _segB != null ||
      _xfBase != null ||
      _tool == Tool.paste;

  /// A polilinha em andamento já pode ser concluída.
  bool get canFinishPolyline => _tool == Tool.polyline && _pts.length >= 2;
  bool get canClosePolyline => _tool == Tool.polyline && _pts.length >= 3;

  ToolHint get hint {
    switch (_tool) {
      case Tool.line:
        return _pts.isEmpty ? ToolHint.lineStart : ToolHint.lineNext;
      case Tool.rect:
        return _pts.isEmpty ? ToolHint.rectFrom : ToolHint.rectTo;
      case Tool.circle:
        return _pts.isEmpty ? ToolHint.circleCenter : ToolHint.circleRadius;
      case Tool.arc:
        if (arcByCenter) {
          return switch (_pts.length) {
            0 => ToolHint.arcCenter,
            1 => ToolHint.arcFrom,
            _ => ToolHint.arcTo,
          };
        }
        return switch (_pts.length) {
          0 => ToolHint.arcStart,
          1 => ToolHint.arcThrough,
          _ => ToolHint.arcEnd,
        };
      case Tool.polyline:
        return _pts.isEmpty ? ToolHint.arcStart : ToolHint.polyNext;
      case Tool.offset:
        return _pickShape == null ? ToolHint.offsetPick : ToolHint.offsetSide;
      case Tool.dim:
        switch (dimKind) {
          case DimKind.aligned || DimKind.horizontal || DimKind.vertical:
            return switch (_pts.length) {
              0 => ToolHint.dimFirst,
              1 => ToolHint.dimSecond,
              _ => ToolHint.dimPlace,
            };
          case DimKind.radius || DimKind.diameter:
            return _pickShape == null ? ToolHint.dimPickCircle : ToolHint.dimPlaceText;
          case DimKind.angular:
            if (_segA == null) return ToolHint.dimPickLine1;
            if (_segB == null) return ToolHint.dimPickLine2;
            return ToolHint.dimPlaceArc;
        }
      case Tool.move || Tool.copy || Tool.rotate || Tool.mirror || Tool.scale:
        if (_xfPicking) return ToolHint.xfPick;
        if (_xfBase == null) return _tool == Tool.mirror ? ToolHint.xfMirrorFrom : ToolHint.xfBase;
        return switch (_tool) {
          Tool.rotate => ToolHint.xfRotate,
          Tool.scale => ToolHint.xfScale,
          Tool.mirror => ToolHint.xfMirrorTo,
          _ => ToolHint.xfMoveTo,
        };
      case Tool.paste:
        return ToolHint.pastePlace;
      default:
        return ToolHint.none;
    }
  }

  void _notice(Notice n, [String? arg]) {
    notice = n;
    noticeArg = arg;
    notifyListeners();
  }

  /// Cancela a operação por cliques em andamento. Falso se não havia nada.
  bool cancelPending() {
    final had = hasPending || notice != null;
    final hadPending = hasPending;
    final keepSelection = _tool.isTransform || _tool == Tool.paste;
    if (_tool == Tool.paste) _tool = Tool.select;
    _clearPending();
    draft = null;
    notice = null;
    if (hadPending && !keepSelection) _selection = {};
    if (had) notifyListeners();
    return hadPending;
  }

  /// Ponto de onde o próximo clique parte, para o ortogonal e a trava da
  /// perspectiva. O retângulo não tem: preso a um eixo, ele ficaria sem altura.
  /// A cota também não: ela mede os pontos clicados, em qualquer direção.
  Vec2? get _clickFrom {
    if (_pts.isEmpty || _tool == Tool.rect || _tool == Tool.dim) return null;
    // No arco pelo centro, os dois lados saem do centro.
    return _tool == Tool.arc && arcByCenter ? _pts.first : _pts.last;
  }

  /// Clique da ferramenta ativa.
  void clickAt(Vec2 world) {
    if (!_tool.isClickTool) return;
    notice = null;
    switch (_tool) {
      case Tool.line || Tool.rect || Tool.circle:
        // No toque não há cursor passando: sem isto, a prévia usaria o antigo.
        final p = cursor = snapPoint(world, from: _clickFrom);
        _clickDraw(p);
      case Tool.arc:
        _clickArc(cursor = snapPoint(world, from: _clickFrom));
      case Tool.polyline:
        _clickPolyline(cursor = snapPoint(world, from: _clickFrom));
      case Tool.offset:
        _clickOffset(world);
      case Tool.dim:
        if (_dimUsesPoint) cursor = snapPoint(world);
        _clickDim(world);
      case Tool.move || Tool.copy || Tool.rotate || Tool.mirror || Tool.scale:
        _clickTransform(world);
      case Tool.paste:
        _placePaste(snapPoint(world));
      default:
        break;
    }
    _updatePreview();
    notifyListeners();
  }

  /// Linha, retângulo e círculo: o primeiro clique começa e o segundo termina.
  /// A linha continua do último ponto; clicar de novo nele termina a sequência.
  void _clickDraw(Vec2 p) {
    final now = DateTime.now();
    final last = _lastClickAt;
    final quick = last != null && now.difference(last).inMilliseconds < 450;
    _lastClickAt = now;
    if (_pts.isEmpty) {
      _pts.add(p);
      return;
    }
    // O segundo toque de um toque duplo raramente cai no mesmo pixel.
    final again = _tool == Tool.line && quick && p.distanceTo(_pts.last) * scale < handleRadiusPx;
    final shape = _build(_pts.last, p);
    if (again || shape == null || !_isMeaningful(shape)) {
      if (_chainIds.isNotEmpty) _clearPending();
      return;
    }
    if (_tool == Tool.line) {
      _pts.add(p);
      _chainIds.add(shape.id);
      addShape(shape, select: false);
    } else {
      _clearPending();
      addShape(shape);
    }
  }

  /// Termina a sequência de linhas; os trechos já criados ficam. Falso se não
  /// havia nenhuma em andamento.
  bool finishLine() {
    if (_tool != Tool.line || _pts.isEmpty) return false;
    _clearPending();
    notifyListeners();
    return true;
  }

  ArcShape? _arcFrom(Vec2 a, Vec2 b, Vec2 c) => arcByCenter
      ? ArcShape.fromCenter(id: _draftId, layer: activeLayer, center: a, from: b, to: c)
      : ArcShape.throughPoints(id: _draftId, layer: activeLayer, p1: a, pm: b, p2: c);

  void _clickArc(Vec2 p) {
    if (_pts.isNotEmpty && p == _pts.last) return;
    if (_pts.length < 2) {
      _pts.add(p);
      return;
    }
    final arc = _arcFrom(_pts[0], _pts[1], p);
    if (arc == null) {
      notice = Notice.arcCollinear;
      return;
    }
    _pts.clear();
    draft = null;
    final done = ArcShape(
      id: newId(),
      layer: arc.layer,
      style: nextStyle,
      center: arc.center,
      radius: arc.radius,
      start: arc.start,
      end: arc.end,
    );
    addShape(done, select: false);
  }

  void _clickPolyline(Vec2 p) {
    final now = DateTime.now();
    final last = _lastClickAt;
    final quick = last != null && now.difference(last).inMilliseconds < 450;
    if (_pts.length >= 2 && quick && p.distanceTo(_pts.last) * scale < 6) {
      finishPolyline();
      return;
    }
    if (_pts.length >= 3 && p.distanceTo(_pts.first) * scale < 8) {
      finishPolyline(closed: true);
      return;
    }
    if (_pts.isNotEmpty && p.distanceTo(_pts.last) * scale < 1) return;
    _pts.add(p);
    _lastClickAt = now;
  }

  /// Conclui a polilinha em andamento. Com [closed], liga o último vértice
  /// ao primeiro. Falso se há vértices de menos.
  bool finishPolyline({bool closed = false}) {
    if (_tool != Tool.polyline) return false;
    if (_pts.length < (closed ? 3 : 2)) {
      _notice(Notice.polylineTooShort);
      return false;
    }
    final poly = PolylineShape(
      id: newId(),
      layer: activeLayer,
      style: nextStyle,
      points: List.unmodifiable(_pts),
      closed: closed,
    );
    _pts.clear();
    draft = null;
    _lastClickAt = null;
    addShape(poly, select: false);
    return true;
  }

  /// Remove o último vértice da polilinha em andamento.
  void removeLastVertex() {
    if (_tool != Tool.polyline || _pts.isEmpty) return;
    _pts.removeLast();
    _updatePreview();
    notifyListeners();
  }

  void _clickOffset(Vec2 world) {
    final source = _pickShape;
    if (source == null) {
      final hit = hitAt(world);
      if (hit == null) return;
      if (hit is DimensionShape) {
        notice = Notice.offsetUnsupported;
        return;
      }
      _pickShape = hit;
      _selection = {hit.id};
      return;
    }
    final result = offsetShape(source, offsetDistanceMm, world, id: newId());
    final shape = result.shape;
    if (shape == null) {
      notice = switch (result.error!) {
        OffsetError.unsupported => Notice.offsetUnsupported,
        OffsetError.tooSmall => Notice.offsetTooSmall,
        OffsetError.invalid => Notice.offsetInvalid,
      };
      return;
    }
    _pickShape = null;
    draft = null;
    addShape(shape, select: false);
  }

  /// Segmento (de qualquer objeto de contorno reto) mais próximo de [world].
  (Segment, Vec2)? _pickSegment(Vec2 world) {
    final tolerance = 8 / scale;
    Segment? best;
    var bestDistance = tolerance;
    for (final shape in document.visibleShapes) {
      if (shape is CircleShape || shape is ArcShape || shape is DimensionShape) continue;
      for (final seg in shape.segments) {
        final d = distanceToSegment(world, seg.$1, seg.$2);
        if (d <= bestDistance) {
          bestDistance = d;
          best = seg;
        }
      }
    }
    final seg = best;
    return seg == null ? null : (seg, world);
  }

  /// O próximo clique da cota marca um ponto (e não escolhe um objeto).
  bool get _dimUsesPoint => switch (dimKind) {
        DimKind.aligned || DimKind.horizontal || DimKind.vertical => true,
        DimKind.radius || DimKind.diameter => _pickShape != null,
        DimKind.angular => _segB != null,
      };

  void _clickDim(Vec2 world) {
    switch (dimKind) {
      case DimKind.aligned || DimKind.horizontal || DimKind.vertical:
        final p = snapPoint(world);
        if (_pts.length < 2) {
          if (_pts.isNotEmpty && p == _pts.last) return;
          _pts.add(p);
          return;
        }
        final dim = _buildDim(p);
        if (dim == null) return;
        _pts.clear();
        draft = null;
        addShape(dim, select: false);
      case DimKind.radius || DimKind.diameter:
        final source = _pickShape;
        if (source == null) {
          final hit = hitAt(world);
          if (hit is CircleShape || hit is ArcShape) {
            _pickShape = hit;
          } else {
            notice = Notice.dimNeedsCircle;
          }
          return;
        }
        final dim = _buildDim(snapPoint(world));
        if (dim == null) return;
        _pickShape = null;
        draft = null;
        addShape(dim, select: false);
      case DimKind.angular:
        if (_segA == null || _segB == null) {
          final picked = _pickSegment(world);
          if (picked == null) {
            notice = Notice.dimNeedsLine;
            return;
          }
          if (_segA == null) {
            _segA = picked.$1;
            _clickA = world;
          } else {
            if (infiniteLineIntersection(_segA!, picked.$1) == null) {
              notice = Notice.dimParallel;
              return;
            }
            _segB = picked.$1;
            _clickB = world;
          }
          return;
        }
        final dim = _buildDim(snapPoint(world));
        if (dim == null) return;
        _segA = _segB = _clickA = _clickB = null;
        draft = null;
        addShape(dim, select: false);
    }
  }

  /// As cotas não têm traço tracejado nem pontilhado.
  ShapeStyle get _dimStyle => nextStyle.copyWith(dash: LineDash.solid);

  /// Cota com a linha/arco passando por [place], a partir do que já foi clicado.
  DimensionShape? _buildDim(Vec2 place) {
    switch (dimKind) {
      case DimKind.aligned || DimKind.horizontal || DimKind.vertical:
        if (_pts.length < 2) return null;
        return DimensionShape(
          id: _draftId,
          layer: activeLayer,
          style: _dimStyle,
          dimKind: dimKind,
          p1: _pts[0],
          p2: _pts[1],
          place: place,
        );
      case DimKind.radius || DimKind.diameter:
        final source = _pickShape;
        final Vec2 center;
        final double radius;
        if (source is CircleShape) {
          center = source.center;
          radius = source.radius;
        } else if (source is ArcShape) {
          center = source.center;
          radius = source.radius;
        } else {
          return null;
        }
        if (place.distanceTo(center) < 1e-9) return null;
        final p2 = center + (place - center).unit * radius;
        return DimensionShape(
          id: _draftId,
          layer: activeLayer,
          style: _dimStyle,
          dimKind: dimKind,
          p1: center,
          p2: p2,
          place: p2,
        );
      case DimKind.angular:
        final a = _segA, b = _segB, ca = _clickA, cb = _clickB;
        if (a == null || b == null || ca == null || cb == null) return null;
        final v = infiniteLineIntersection(a, b);
        if (v == null) return null;
        Vec2 onRay(Segment s, Vec2 click) {
          final u = (s.$2 - s.$1).unit;
          final t = (click - v).dot(u);
          final dir = t >= 0 ? u : u * -1;
          return v + dir * math.max(t.abs(), 1e-6);
        }

        return DimensionShape(
          id: _draftId,
          layer: activeLayer,
          style: _dimStyle,
          dimKind: dimKind,
          p1: v,
          p2: onRay(a, ca),
          p3: onRay(b, cb),
          place: place,
        );
    }
  }

  /// Atualiza a pré-visualização da operação em andamento a partir do cursor.
  void _updatePreview() {
    final p = cursor;
    if (p == null || !_tool.isClickTool) return;
    if (_tool.isTransform || _tool == Tool.paste) {
      _updateTransformPreview(p);
      return;
    }
    draft = switch (_tool) {
      Tool.line || Tool.rect || Tool.circle => _pts.isEmpty ? null : _build(_pts.last, p),
      Tool.arc => _arcPreview(p),
      Tool.polyline => _pts.isEmpty
          ? null
          : PolylineShape(id: _draftId, layer: activeLayer, points: [..._pts, p]),
      Tool.offset => _offsetPreview(p),
      Tool.dim => _dimPreview(p),
      _ => null,
    };
  }

  Shape? _arcPreview(Vec2 p) {
    if (_pts.isEmpty) return null;
    if (_pts.length == 1) {
      return arcByCenter
          ? CircleShape(
              id: _draftId, layer: activeLayer, center: _pts[0], radius: _pts[0].distanceTo(p))
          : LineShape(id: _draftId, layer: activeLayer, a: _pts[0], b: p);
    }
    return _arcFrom(_pts[0], _pts[1], p) ??
        LineShape(id: _draftId, layer: activeLayer, a: _pts[0], b: p);
  }

  Shape? _offsetPreview(Vec2 p) {
    final source = _pickShape;
    if (source == null) return null;
    final result = offsetShape(source, offsetDistanceMm, p, id: _draftId);
    offsetError = result.error;
    return result.shape;
  }

  Shape? _dimPreview(Vec2 p) {
    switch (dimKind) {
      case DimKind.aligned || DimKind.horizontal || DimKind.vertical:
        if (_pts.isEmpty) return null;
        if (_pts.length == 1) return LineShape(id: _draftId, layer: activeLayer, a: _pts[0], b: p);
        return _buildDim(p);
      case DimKind.radius || DimKind.diameter:
        return _pickShape == null ? null : _buildDim(p);
      case DimKind.angular:
        return _segB == null ? null : _buildDim(p);
    }
  }

  void setDimKind(DimKind kind) {
    dimKind = kind;
    _clearPending();
    _tool = Tool.dim;
    _selection = {};
    notice = null;
    notifyListeners();
  }

  /// Ativa o offset; com um objeto selecionado, já parte dele.
  void startOffset() {
    final source = selected;
    setTool(Tool.offset);
    if (source != null && source is! DimensionShape) {
      _pickShape = source;
      notifyListeners();
    }
  }

  void setArcByCenter(bool value) {
    arcByCenter = value;
    _clearPending();
    notifyListeners();
  }

  void setOffsetDistance(double mm) {
    if (!(mm > 0)) return;
    offsetDistanceMm = mm;
    _updatePreview();
    notifyListeners();
  }

  // ------------------------------------------------- barra de comandos

  /// Texto para começar a barra de comandos (o número que abriu a barra).
  String? commandBarSeed;

  void openCommandBar({String? seed}) {
    commandBarOpen = true;
    commandBarSeed = seed;
    notifyListeners();
  }

  void closeCommandBar() {
    commandBarOpen = false;
    notifyListeners();
  }

  /// Executa o texto digitado na barra de comandos.
  CommandResult runCommand(String input) {
    if (input.trim().isEmpty) return CommandResult.empty;
    if (_tool.isTransform && applyTransformValue(input)) return CommandResult.ok;
    final cmd = parseCommand(input);
    if (cmd == null) {
      _notice(Notice.unknownCommand, input.trim().split(RegExp(r'\s+')).first);
      return CommandResult.unknown;
    }
    notice = null;
    final onOff = cmd.onOff;
    void apply(bool current, VoidCallback toggle) {
      if (onOff == null || onOff != current) toggle();
    }

    switch (cmd.def.id) {
      case CommandId.save:
        onFileCommand?.call(FileCommand.save, cmd.args, onOff);
      case CommandId.saveAs:
        onFileCommand?.call(FileCommand.saveAs, cmd.args, onOff);
      case CommandId.export:
        onFileCommand?.call(FileCommand.export, cmd.args, onOff);
      case CommandId.autosave:
        onFileCommand?.call(FileCommand.autosave, cmd.args, onOff);
      case CommandId.select:
        setTool(Tool.select);
      case CommandId.pan:
        setTool(Tool.pan);
      case CommandId.line:
        setTool(Tool.line);
      case CommandId.rect:
        setTool(Tool.rect);
      case CommandId.circle:
        setTool(Tool.circle);
      case CommandId.arc:
        final byCenter = cmd.args.isNotEmpty && (cmd.args.first == 'c' || cmd.args.first == 'center');
        setTool(Tool.arc);
        setArcByCenter(byCenter);
      case CommandId.polyline:
        setTool(Tool.polyline);
      case CommandId.move:
        _startTransform(Tool.move, cmd.args);
      case CommandId.copy:
        _startTransform(Tool.copy, cmd.args);
      case CommandId.rotate:
        _startTransform(Tool.rotate, cmd.args);
      case CommandId.mirror:
        _startTransform(Tool.mirror, cmd.args);
      case CommandId.scale:
        _startTransform(Tool.scale, cmd.args);
      case CommandId.paste:
        startPaste();
      case CommandId.duplicate:
        duplicateSelection();
      case CommandId.brush:
        if (cmd.args.isNotEmpty) {
          final value = double.tryParse(cmd.args.first.replaceAll(',', '.'));
          if (value != null) setBrushWidth(value);
        }
        setTool(Tool.brush);
      case CommandId.perspective:
        final arg = cmd.args.isEmpty ? null : cmd.args.first;
        if (onOff == false) {
          hidePerspective();
        } else {
          if (arg == '1' || arg == '2') {
            showPerspective();
            setPerspectiveMode(arg == '1' ? PerspectiveMode.onePoint : PerspectiveMode.twoPoint);
          }
          setTool(Tool.perspective);
        }
      case CommandId.offset:
        if (cmd.args.isNotEmpty) {
          final value = LengthUnit.parseNumber(cmd.args.first);
          if (value != null && value > 0) offsetDistanceMm = document.unit.toMm(value);
        }
        setTool(Tool.offset);
        notifyListeners();
      case CommandId.undo:
        undo();
      case CommandId.redo:
        redo();
      case CommandId.erase:
        deleteSelected();
      case CommandId.selectAll:
        selectAll();
      case CommandId.dim:
        setDimKind(DimKind.aligned);
      case CommandId.dimH:
        setDimKind(DimKind.horizontal);
      case CommandId.dimV:
        setDimKind(DimKind.vertical);
      case CommandId.dimR:
        setDimKind(DimKind.radius);
      case CommandId.dimD:
        setDimKind(DimKind.diameter);
      case CommandId.dimA:
        setDimKind(DimKind.angular);
      case CommandId.zoomIn:
        zoomBy(1.25);
      case CommandId.zoomOut:
        zoomBy(0.8);
      case CommandId.fit:
        fit(viewSize);
      case CommandId.rulers:
        apply(showRulers, toggleRulers);
      case CommandId.unit:
        if (cmd.args.isNotEmpty) {
          for (final u in LengthUnit.values) {
            if (u.name == cmd.args.first) setUnit(u);
          }
        }
      case CommandId.grid:
        apply(snapGrid, toggleSnapGrid);
      case CommandId.snap:
        apply(snapPointsOn, toggleSnapPoints);
      case CommandId.endpoint:
        apply(snapEndpoint, toggleSnapEndpoint);
      case CommandId.midpoint:
        apply(snapMidpoint, toggleSnapMidpoint);
      case CommandId.center:
        apply(snapCenter, toggleSnapCenter);
      case CommandId.intersection:
        apply(snapIntersection, toggleSnapIntersection);
      case CommandId.ortho:
        apply(ortho, toggleOrtho);
      case CommandId.help:
        onHelp?.call();
    }
    return CommandResult.ok;
  }

  // ------------------------------------------------- mover, girar, copiar

  /// A ferramenta de modificação está esperando a seleção (toque nos
  /// objetos ou janela, depois Enter).
  bool get transformPicking => _tool.isTransform && _xfPicking;

  /// Ponto base da modificação, depois do primeiro clique.
  Vec2? get transformBase => _xfBase;

  /// Valor digitado antes do ponto base ("rotate 45"), aplicado no clique.
  String? get pendingTransformValue => _xfPendingValue;

  /// A modificação espera um valor digitado (distância, ângulo, fator).
  bool get awaitsTransformValue => _tool.isTransform && !_xfPicking && _xfBase != null;

  /// Quantos objetos estão na área de transferência.
  int get clipboardCount => _clipboard.length;

  /// A cópia fica no lugar e o original também (opção "Manter original").
  bool get keepsOriginal => _tool == Tool.copy || keepOriginal;

  void toggleKeepOriginal() {
    keepOriginal = !keepOriginal;
    _updatePreview();
    notifyListeners();
  }

  /// Enter na fase de seleção: segue para o ponto base.
  bool confirmTransformPick() {
    if (!transformPicking) return false;
    if (_selection.isEmpty) {
      _notice(Notice.nothingSelected);
      return true;
    }
    _xfPicking = false;
    notice = null;
    notifyListeners();
    return true;
  }

  void _clickTransform(Vec2 world) {
    if (_xfPicking) {
      final hit = hitAt(world);
      if (hit != null) toggleSelect(hit.id);
      return;
    }
    if (_selection.isEmpty) {
      _xfPicking = true;
      _xfBase = null;
      return;
    }
    final base = _xfBase;
    if (base == null) {
      final p = snapPoint(world);
      _xfBase = p;
      cursor = p;
      final pending = _xfPendingValue;
      _xfPendingValue = null;
      if (pending != null) applyTransformValue(pending);
      return;
    }
    final t = _cursorTransform(base, snapPoint(world, from: base));
    if (t != null) _commitTransform(t);
  }

  /// Transformação pelo cursor: deslocamento, ângulo do cursor, distância
  /// (1 m = 1x) ou eixo do espelho.
  Transform2D? _cursorTransform(Vec2 base, Vec2 p) {
    switch (_tool) {
      case Tool.move || Tool.copy:
        return Transform2D.translate(p - base);
      case Tool.rotate:
        if (p.distanceTo(base) < 1e-9) return null;
        return Transform2D.rotate(base, angleOf(base, p));
      case Tool.scale:
        final k = p.distanceTo(base) / 1000;
        return k > 0.01 ? Transform2D.scaleAbout(base, k) : null;
      case Tool.mirror:
        if (p.distanceTo(base) < 1e-6) return null;
        return Transform2D.mirror(base, p);
      default:
        return null;
    }
  }

  Shape _cloneShape(Shape s, Transform2D? t) {
    final moved = t == null ? s : s.transformed(t);
    return Shape.fromJson({...moved.toJson(), 'id': newId()});
  }

  /// "rotate 45": escolhe a ferramenta e guarda o valor para depois do
  /// ponto base.
  void _startTransform(Tool tool, List<String> args) {
    if (_tool == tool) _clearPending();
    setTool(tool);
    if (args.isNotEmpty) {
      final v = args.join(' ');
      if (_isTransformValue(v)) {
        _xfPendingValue = v;
        notifyListeners();
      }
    }
  }

  /// Aplica [t] à seleção, movendo os objetos ou criando cópias.
  void _commitTransform(Transform2D t) {
    final shapes = selectedShapes;
    if (shapes.isEmpty) return;
    _pushUndo();
    if (keepsOriginal) {
      final out = [for (final s in shapes) _cloneShape(s, t)];
      document.shapes = [...document.shapes, ...out];
      // Na cópia repetida a seleção fica nos originais, para a próxima cópia.
      if (_tool != Tool.copy && _tool != Tool.mirror) _selection = {for (final s in out) s.id};
    } else {
      document.shapes = [
        for (final s in document.shapes) _selection.contains(s.id) ? s.transformed(t) : s,
      ];
    }
    if (_tool == Tool.copy) {
      // Copiar repete até o Esc, a partir do mesmo ponto base.
      _updatePreview();
    } else {
      _xfBase = null;
      transformPreview = const [];
      _tool = Tool.select;
      draft = null;
    }
    _vertexIndex = null;
    _changed();
  }

  /// Valor digitado durante a modificação: "1500" (distância na direção do
  /// cursor), "500,-200" ou "500;-200" (deslocamento, Y para cima), "45"
  /// (graus, anti-horário), "2" (fator). Falso se não for um valor.
  bool applyTransformValue(String text) {
    final v = text.trim();
    if (v.isEmpty || !_tool.isTransform) return false;
    if (_xfPicking || _xfBase == null) {
      if (!_isTransformValue(v)) return false;
      _xfPendingValue = v;
      notifyListeners();
      return true;
    }
    final base = _xfBase!;
    final unit = document.unit;
    Transform2D? t;
    switch (_tool) {
      case Tool.move || Tool.copy:
        final pair = _parsePair(v);
        if (pair != null) {
          t = Transform2D.translate(Vec2(unit.toMm(pair.$1), -unit.toMm(pair.$2)));
        } else {
          final d = LengthUnit.parseNumber(v);
          if (d == null) break;
          final c = cursor ?? _xfCursor;
          final dir = c == null || c.distanceTo(base) < 1e-9 ? 0.0 : angleOf(base, c);
          t = Transform2D.translate(pointOnCircle(Vec2(0, 0), unit.toMm(d), dir));
        }
      case Tool.rotate:
        final deg = LengthUnit.parseNumber(v);
        if (deg != null) t = Transform2D.rotate(base, deg * math.pi / 180);
      case Tool.scale:
        final k = LengthUnit.parseNumber(v);
        if (k != null && k > 0) t = Transform2D.scaleAbout(base, k);
      case Tool.mirror:
        final deg = LengthUnit.parseNumber(v);
        if (deg != null) {
          t = Transform2D.mirror(base, pointOnCircle(base, 1000, deg * math.pi / 180));
        }
      default:
        break;
    }
    if (t == null) {
      _notice(Notice.badValue, v);
      return true;
    }
    _commitTransform(t);
    return true;
  }

  static final _pairSemi = RegExp(r'^(-?\d+(?:[.,]\d+)?)\s*;\s*(-?\d+(?:[.,]\d+)?)$');
  static final _pairComma = RegExp(r'^(-?\d+)\s*,\s*(-\d+(?:\.\d+)?|\d{3,}(?:\.\d+)?)$');
  static final _pairSpace = RegExp(r'^(-?\d+(?:[.,]\d+)?)\s+(-?\d+(?:[.,]\d+)?)$');

  static (double, double)? _parsePair(String v) {
    final m = _pairSemi.firstMatch(v) ?? _pairComma.firstMatch(v) ?? _pairSpace.firstMatch(v);
    if (m == null) return null;
    final a = LengthUnit.parseNumber(m.group(1)!);
    final b = LengthUnit.parseNumber(m.group(2)!);
    return a == null || b == null ? null : (a, b);
  }

  static bool _isTransformValue(String v) =>
      _parsePair(v) != null || LengthUnit.parseNumber(v) != null;

  void _updateTransformPreview(Vec2 p) {
    draft = null;
    if (_tool == Tool.paste) {
      transformPreview = [for (final s in _clipboard) s.transformed(_pasteTransform(p))];
      return;
    }
    final base = _xfBase;
    final t = base == null ? null : _cursorTransform(base, p);
    transformPreview = t == null ? const [] : [for (final s in selectedShapes) s.transformed(t)];
  }

  // Área de transferência.

  /// Ctrl+C: guarda uma cópia da seleção.
  void copySelection() {
    final shapes = selectedShapes;
    if (shapes.isEmpty) return;
    _clipboard = shapes;
    _notice(Notice.copied, '${shapes.length}');
  }

  BBox? _boundsOf(List<Shape> shapes) {
    BBox? box;
    for (final s in shapes) {
      box = box == null ? s.bounds : box.union(s.bounds);
    }
    return box;
  }

  Transform2D _pasteTransform(Vec2 at) {
    final box = _boundsOf(_clipboard);
    return Transform2D.translate(box == null ? const Vec2(0, 0) : at - box.center);
  }

  /// Ctrl+V: o colado acompanha o cursor até o clique.
  void startPaste() {
    if (_clipboard.isEmpty) return;
    _clearPending();
    _tool = Tool.paste;
    notice = null;
    final at = cursor ?? _boundsOf(_clipboard)!.center;
    cursor = at;
    _updateTransformPreview(at);
    notifyListeners();
  }

  void _placePaste(Vec2 at) {
    if (_clipboard.isEmpty) return;
    final t = _pasteTransform(at);
    final out = [
      for (final s in _clipboard)
        // A camada pode ter sumido ao desfazer a criação dela.
        _cloneShape(s.layer < document.layerCount ? s : s.onLayer(activeLayer), t),
    ];
    _pushUndo();
    document.shapes = [...document.shapes, ...out];
    _selection = {for (final s in out) s.id};
    _vertexIndex = null;
    _tool = Tool.select;
    transformPreview = const [];
    _changed();
  }

  /// Ctrl+D: duplica a seleção um pouco ao lado (20 px na tela).
  void duplicateSelection() {
    final shapes = selectedShapes;
    if (shapes.isEmpty) return;
    final t = Transform2D.translate(Vec2(20 / scale, 20 / scale));
    final out = [for (final s in shapes) _cloneShape(s, t)];
    _pushUndo();
    document.shapes = [...document.shapes, ...out];
    _selection = {for (final s in out) s.id};
    _vertexIndex = null;
    _changed();
  }

  // ------------------------------------------------------------------ pincel

  /// Espessura do pincel, em pixels.
  double brushWidthPx = defaultBrushWidth;

  /// 0 (fiel ao gesto) a 3 (bem suave).
  int brushSmoothing = 1;

  /// Usa a pressão da caneta, quando ela informa.
  bool brushPressure = true;

  List<Vec2> _brushPts = [];
  List<double>? _brushPr;
  bool _brushing = false;

  bool get isBrushing => _brushing;

  void setBrushWidth(double px) {
    brushWidthPx = px.clamp(0.5, 30).toDouble();
    _prefsChanged();
  }

  void setBrushSmoothing(int level) {
    brushSmoothing = level.clamp(0, 3).toInt();
    _prefsChanged();
  }

  void toggleBrushPressure() {
    brushPressure = !brushPressure;
    _prefsChanged();
  }

  /// Começa um traço em [world]. [pressure] (0 a 1) vem de canetas com
  /// sensor de pressão; mouse e dedo não informam.
  void brushStart(Vec2 world, {double? pressure}) {
    if (_tool != Tool.brush) return;
    _brushing = true;
    _draftId = newId();
    _brushPts = [world];
    _brushPr = brushPressure && pressure != null ? [pressure] : null;
    cursor = world;
    _updateBrushDraft();
    notifyListeners();
  }

  void brushMove(Vec2 world, {double? pressure}) {
    if (!_brushing) return;
    // Ignora movimentos de menos de ~1 pixel: o traço não ganha nada com eles.
    if (world.distanceTo(_brushPts.last) * scale < 1.2) return;
    _brushPts.add(world);
    final pr = _brushPr;
    if (pr != null) pr.add(pressure ?? pr.last);
    cursor = world;
    _updateBrushDraft();
    notifyListeners();
  }

  ShapeStyle get _brushStyle => nextStyle.copyWith(width: brushWidthPx);

  void _updateBrushDraft() {
    draft = FreehandShape(
      id: _draftId,
      layer: activeLayer,
      style: _brushStyle,
      points: List.of(_brushPts),
      pressures: _brushPr == null ? null : List.of(_brushPr!),
    );
  }

  /// Termina o traço: simplifica, suaviza e grava no desenho.
  void brushEnd() {
    if (!_brushing) return;
    final raw = StrokePoints(_brushPts, _brushPr);
    _brushing = false;
    _brushPts = [];
    _brushPr = null;
    draft = null;
    final done = raw.points.length < 2
        ? raw
        : finishStroke(raw, smoothing: brushSmoothing, scale: scale);
    addShape(
      FreehandShape(
        id: _draftId,
        layer: activeLayer,
        style: _brushStyle,
        points: List.unmodifiable(done.points),
        pressures: done.pressures,
      ),
      select: false,
    );
  }

  void brushCancel() {
    if (!_brushing) return;
    _brushing = false;
    _brushPts = [];
    _brushPr = null;
    draft = null;
    notifyListeners();
  }

  // ------------------------------------------------------------- perspectiva

  PerspectiveGrid? _nodesFor;
  List<Vec2> _nodes = const [];
  PerspectiveHandle? _perspDrag;

  PerspectiveGrid? get perspective => document.perspective;

  /// Área do desenho que aparece na tela, em mm.
  BBox visibleWorldBox() {
    final size = viewSize.isEmpty ? const Size(1000, 700) : viewSize;
    final a = toWorld(Offset.zero);
    final b = toWorld(Offset(size.width, size.height));
    return BBox(a.x, a.y, b.x - a.x, b.y - a.y);
  }

  /// Troca a grade por [grid] (um passo no histórico).
  void updatePerspective(PerspectiveGrid grid) {
    _pushUndo();
    document.perspective = grid;
    _changed();
  }

  void togglePerspective() =>
      (perspective?.visible ?? false) ? hidePerspective() : showPerspective();

  /// Mostra a grade; se o desenho ainda não tem uma, cria uma na área visível.
  void showPerspective() {
    final grid = document.perspective;
    if (grid == null) {
      updatePerspective(PerspectiveGrid.fitting(visibleWorldBox()));
    } else if (!grid.visible) {
      updatePerspective(grid.copyWith(visible: true));
    } else {
      notifyListeners();
    }
  }

  void hidePerspective() {
    final grid = document.perspective;
    if (grid == null || !grid.visible) return;
    updatePerspective(grid.copyWith(visible: false));
    if (_tool == Tool.perspective) setTool(Tool.select);
  }

  void setPerspectiveMode(PerspectiveMode mode) {
    final grid = document.perspective;
    if (grid == null || grid.mode == mode) return;
    final width = grid.width > 0 ? grid.width : (grid.vpRight - grid.vpLeft).abs() * 0.25;
    updatePerspective(grid.copyWith(mode: mode, width: width));
  }

  void toggleSnapPerspective() {
    snapPerspective = !snapPerspective;
    _prefsChanged();
  }

  /// Alça da grade sob [world] (só com a ferramenta Perspectiva).
  PerspectiveHandle? perspectiveHandleAt(Vec2 world) {
    final grid = document.perspective;
    if (_tool != Tool.perspective || grid == null || !grid.visible) return null;
    var best = 12 / scale;
    PerspectiveHandle? found;
    for (final e in grid.handles().entries) {
      final d = world.distanceTo(e.value);
      if (d < best) {
        best = d;
        found = e.key;
      }
    }
    return found;
  }

  void beginPerspectiveDrag(PerspectiveHandle handle) {
    _perspDrag = handle;
    beginMove();
  }

  void dragPerspective(Vec2 world) {
    final handle = _perspDrag;
    final grid = document.perspective;
    if (handle == null || grid == null) return;
    _moved = true;
    document.perspective = grid.moveHandle(handle, world);
    _changed();
  }

  void endPerspectiveDrag() {
    _perspDrag = null;
    endMove();
  }

  // -------------------------------------------------------------- conteúdo

  void addShape(Shape shape, {bool select = true}) {
    _pushUndo();
    document.shapes = [...document.shapes, shape];
    _draftId = newId(); // o próximo objeto não pode repetir a identificação
    _selection = select ? {shape.id} : {};
    _vertexIndex = null;
    _changed();
  }

  void deleteSelected() {
    if (_selection.isEmpty) return;
    final vertex = selectedVertex;
    final shape = selected;
    if (vertex != null && shape is PolylineShape) {
      final reduced = shape.withoutVertex(vertex);
      if (reduced != null) {
        _vertexIndex = null;
        updateShape(reduced);
        return;
      }
    }
    _pushUndo();
    document.shapes = document.shapes.where((s) => !_selection.contains(s.id)).toList();
    _selection = {};
    _dropStalePending();
    _changed();
  }

  /// O vértice selecionado pode ser apagado sem desfazer a polilinha.
  bool get canRemoveVertex {
    final shape = selected;
    return shape is PolylineShape &&
        selectedVertex != null &&
        shape.vertexCount > shape.minVertices;
  }

  /// Insere um vértice na polilinha selecionada e o deixa selecionado: no
  /// meio do trecho que sai do vértice selecionado ou, sem um, do mais longo.
  void insertVertex() {
    final shape = selected;
    if (shape is! PolylineShape || shape.segmentCount == 0) return;
    final middles = shape.midpoints;
    final int segment;
    final vertex = selectedVertex;
    if (vertex != null) {
      segment = math.min(vertex, shape.segmentCount - 1);
    } else {
      double lengthOf(int i) =>
          shape.points[i].distanceTo(shape.points[(i + 1) % shape.vertexCount]);
      var longest = 0;
      for (var i = 1; i < shape.segmentCount; i++) {
        if (lengthOf(i) > lengthOf(longest)) longest = i;
      }
      segment = longest;
    }
    _vertexShapeId = shape.id;
    _vertexIndex = segment + 1;
    updateShape(shape.withVertexInserted(segment, middles[segment]));
  }

  /// Apaga o vértice selecionado (e nunca a polilinha inteira).
  void removeVertex() {
    if (canRemoveVertex) deleteSelected();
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
  /// Aparência dos próximos objetos desenhados. Cor e espessura nulas seguem a
  /// camada. A espessura do pincel fica em [brushWidthPx].
  ShapeStyle nextStyle = const ShapeStyle();

  static const defaultBrushWidth = 2.5;

  /// Muda a aparência da seleção. Sem seleção, ou enquanto uma ferramenta de
  /// desenho está ativa, muda também a dos próximos objetos.
  void setStyle({
    int? color,
    double? width,
    LineDash? dash,
    bool resetColor = false,
    bool resetWidth = false,
    bool record = true,
  }) {
    if (_selection.isEmpty || _tool.createsShape) {
      final brush = _tool == Tool.brush;
      if (brush && resetWidth) {
        setBrushWidth(defaultBrushWidth);
      } else if (brush && width != null) {
        setBrushWidth(width);
      }
      nextStyle = nextStyle.copyWith(
        color: color,
        width: brush ? null : width,
        dash: dash,
        resetColor: resetColor,
        resetWidth: resetWidth && !brush,
      );
    }
    if (_selection.isEmpty) {
      notifyListeners();
      return;
    }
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
    _dragOrig = null;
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
    _dragOrig = shape;
    _dragOrigLine = shape is LineShape ? shape : null;
    _snapExclude = {shape.id};
    if (shape is PolylineShape && index < shape.vertexCount) {
      _vertexShapeId = shape.id;
      _vertexIndex = index;
    }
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

    if (orig != null && handle == 2) {
      if (p.distanceTo(orig.a) < minShapeSize || p.distanceTo(orig.b) < minShapeSize) {
        notifyListeners();
        return;
      }
      _moved = true;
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
      var base = _dragOrig;
      if (base is PolylineShape && handle >= base.vertexCount) {
        // Arrastar o ponto médio de um segmento cria um vértice novo ali.
        final segment = handle - base.vertexCount;
        base = base.withVertexInserted(segment, p);
        _dragOrig = base;
        _dragHandle = segment + 1;
        _vertexShapeId = id;
        _vertexIndex = segment + 1;
      }
      final edited = (base ?? shapeById(id)!).moveHandle(_dragHandle!, p);
      // Sobre o próprio centro ou o canto oposto o objeto sumiria.
      if (edited.isDegenerate) {
        notifyListeners();
        return;
      }
      _moved = true;
      document.shapes = [for (final s in document.shapes) s.id == id ? edited : s];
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
      _Snapshot(List.of(document.shapes), [for (final l in document.layers) l.copy()], document.perspective);

  /// Restaura um estado, mantendo a visibilidade atual das camadas quando
  /// a estrutura delas não mudou (ocultar uma camada não é desfeito).
  void _restore(_Snapshot snap) {
    final current = document.layers;
    final sameCount = current.length == snap.layers.length;
    document.shapes = List.of(snap.shapes);
    document.perspective = snap.perspective;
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
    // Desfazer um trecho volta a sequência de linhas para o ponto anterior.
    while (_chainIds.isNotEmpty && shapeById(_chainIds.last) == null) {
      _chainIds.removeLast();
      _pts.removeLast();
    }
    _dropStalePending();
    _updatePreview();
    _changed();
  }

  void redo() {
    if (_redoStack.isEmpty) return;
    finishLine();
    _undoStack.add(_snapshot());
    _restore(_redoStack.removeLast());
    _dropStalePending();
    _updatePreview();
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

  /// Larga o que a operação em andamento já tinha escolhido e não existe mais
  /// (apagado, desfeito ou de uma camada excluída).
  void _dropStalePending() {
    final picked = _pickShape;
    if (picked != null) {
      _pickShape = shapeById(picked.id);
      if (_pickShape == null) draft = null;
    }
    bool gone(Segment? seg) =>
        seg != null && !document.shapes.any((s) => s is! DimensionShape && s.segments.contains(seg));
    if (gone(_segA) || gone(_segB)) {
      _segA = _segB = _clickA = _clickB = null;
      draft = null;
    }
    if (_tool.isTransform && _selection.isEmpty) {
      _xfPicking = true;
      _xfBase = null;
      transformPreview = const [];
    }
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
