import 'dart:convert';

import 'geometry.dart';
import 'perspective.dart';
import 'units.dart';

/// Área de trabalho do desenho. As folhas são medidas em milímetros (paisagem).
enum PageSize {
  unlimited,
  a4,
  a3;

  /// Tamanho em mm, ou null quando a área é ilimitada.
  Vec2? get size => switch (this) {
        PageSize.unlimited => null,
        PageSize.a4 => const Vec2(297, 210),
        PageSize.a3 => const Vec2(420, 297),
      };

  static PageSize fromName(String? name) => PageSize.values.firstWhere(
        (p) => p.name == name,
        orElse: () => PageSize.unlimited,
      );
}

/// Modelos iniciais da tela "Novo desenho".
enum TemplateKind {
  blank,
  plan,
  part,
  free;

  static TemplateKind fromName(String? name) => TemplateKind.values.firstWhere(
        (t) => t.name == name,
        orElse: () => TemplateKind.blank,
      );

  /// Objetos iniciais do modelo, em milímetros.
  List<Shape> seedShapes() {
    switch (this) {
      case TemplateKind.blank:
        return [];
      case TemplateKind.plan:
        return [
          RectShape(id: newId(), layer: 0, origin: const Vec2(0, 0), width: 5000, height: 3500),
          RectShape(id: newId(), layer: 1, origin: const Vec2(400, 2500), width: 1800, height: 600),
          CircleShape(id: newId(), layer: 1, center: const Vec2(3700, 1500), radius: 600),
        ];
      case TemplateKind.part:
        return [
          RectShape(id: newId(), layer: 0, origin: const Vec2(0, 0), width: 120, height: 60),
          CircleShape(id: newId(), layer: 0, center: const Vec2(20, 30), radius: 6),
          CircleShape(id: newId(), layer: 0, center: const Vec2(100, 30), radius: 6),
          CircleShape(id: newId(), layer: 0, center: const Vec2(60, 30), radius: 14),
        ];
      case TemplateKind.free:
        const pts = [Vec2(0, 500), Vec2(800, 0), Vec2(1600, 350), Vec2(2300, -200), Vec2(3000, 300)];
        return [
          for (var i = 0; i < pts.length - 1; i++)
            LineShape(id: newId(), layer: 0, a: pts[i], b: pts[i + 1]),
        ];
    }
  }
}

/// Uma camada do desenho. Os três primeiros nomes ("Paredes", "Mobiliário",
/// "Cotas") vêm das traduções enquanto [name] for nulo.
class Layer {
  Layer({this.name, this.builtin, this.color, this.visible = true});

  /// Nome digitado pelo usuário; nulo usa o nome padrão.
  String? name;

  /// 0, 1 ou 2 para as camadas originais; nulo para as criadas depois.
  final int? builtin;

  /// Cor ARGB do traço; nula usa a cor do tema.
  int? color;
  bool visible;

  Layer copy() => Layer(name: name, builtin: builtin, color: color, visible: visible);

  Map<String, dynamic> toJson() => {
        if (name != null) 'name': name,
        if (builtin != null) 'builtin': builtin,
        if (color != null) 'color': color,
        'visible': visible,
      };

  factory Layer.fromJson(Map<String, dynamic> json) => Layer(
        name: json['name'] as String?,
        builtin: (json['builtin'] as num?)?.toInt(),
        color: (json['color'] as num?)?.toInt(),
        visible: json['visible'] as bool? ?? true,
      );
}

/// Um desenho: objetos, unidade de exibição, área de trabalho e camadas.
/// É salvo como JSON (formato nativo `.skcad`).
class SketchDocument {
  SketchDocument({
    required this.id,
    required this.name,
    required this.unit,
    this.page = PageSize.unlimited,
    List<Shape>? shapes,
    List<Layer>? layers,
    this.perspective,
  })  : shapes = shapes ?? [],
        layers = (layers == null || layers.isEmpty) ? defaultLayers() : layers;

  static const formatVersion = 2;

  final String id;
  String name;
  LengthUnit unit;
  PageSize page;
  List<Shape> shapes;
  List<Layer> layers;

  /// Grade de perspectiva (guia), se o desenho tiver uma.
  PerspectiveGrid? perspective;

  static List<Layer> defaultLayers() => [
        Layer(builtin: 0),
        Layer(builtin: 1),
        Layer(builtin: 2),
      ];

  int get layerCount => layers.length;

  bool isLayerVisible(int index) => index >= 0 && index < layers.length && layers[index].visible;

  Iterable<Shape> get visibleShapes => shapes.where((s) => isLayerVisible(s.layer));

  /// Caixa envolvente de todos os objetos visíveis, ou null se não houver.
  BBox? get contentBounds {
    BBox? box;
    for (final s in visibleShapes) {
      box = box == null ? s.bounds : box.union(s.bounds);
    }
    return box;
  }

  /// Quantos objetos estão na camada [index].
  int shapesOnLayer(int index) => shapes.where((s) => s.layer == index).length;

  /// Cria uma camada no fim da lista e devolve o índice dela.
  int addLayer({String? name}) {
    layers = [...layers, Layer(name: name)];
    return layers.length - 1;
  }

  /// Remove a camada [index] e os objetos dela; as camadas seguintes sobem
  /// uma posição. Não remove a última camada que sobrou.
  bool removeLayer(int index) {
    if (layers.length <= 1 || index < 0 || index >= layers.length) return false;
    shapes = [
      for (final s in shapes)
        if (s.layer != index) s.layer > index ? s.onLayer(s.layer - 1) : s,
    ];
    layers = [
      for (var i = 0; i < layers.length; i++)
        if (i != index) layers[i],
    ];
    return true;
  }

  /// Cópia independente deste desenho com outro [id] (e, se quiser, outro nome).
  SketchDocument cloneAs(String id, {String? name}) {
    final json = jsonDecode(jsonEncode(toJson())) as Map<String, dynamic>;
    json['id'] = id;
    if (name != null) json['name'] = name;
    return SketchDocument.fromJson(json);
  }

  /// O mesmo desenho, sem contar as identificações, que não aparecem.
  bool sameContentAs(SketchDocument other) => _content(this) == _content(other);

  static String _content(SketchDocument doc) => jsonEncode({
        ...doc.toJson(),
        'id': null,
        'shapes': [for (final s in doc.shapes) s.toJson()..remove('id')],
      });

  Map<String, dynamic> toJson() => {
        'version': formatVersion,
        'id': id,
        'name': name,
        'unit': unit.name,
        'page': page.name,
        'layers': layers.map((l) => l.toJson()).toList(),
        'shapes': shapes.map((s) => s.toJson()).toList(),
        if (perspective != null) 'persp': perspective!.toJson(),
      };

  factory SketchDocument.fromJson(Map<String, dynamic> json) {
    // Versão 1 guardava só a visibilidade (lista de booleanos) das 3 camadas.
    final rawLayers = (json['layers'] as List?) ?? const [];
    final layers = <Layer>[];
    for (var i = 0; i < rawLayers.length; i++) {
      final item = rawLayers[i];
      if (item is bool) {
        layers.add(Layer(builtin: i < 3 ? i : null, visible: item));
      } else if (item is Map) {
        layers.add(Layer.fromJson(item.cast<String, dynamic>()));
      }
    }
    // Versões antigas repetiam a identificação das cotas: apagar uma apagava a
    // outra. Aqui cada objeto volta a ter a sua.
    final seen = <String>{};
    final shapes = <Shape>[];
    for (final e in (json['shapes'] as List?) ?? const []) {
      final data = (e as Map).cast<String, dynamic>();
      final shape = Shape.fromJson(data);
      shapes.add(seen.add(shape.id) ? shape : Shape.fromJson({...data, 'id': newId()}));
    }
    return SketchDocument(
      id: json['id'] as String,
      name: json['name'] as String,
      unit: LengthUnit.fromName(json['unit'] as String?),
      page: PageSize.fromName(json['page'] as String?),
      layers: layers,
      shapes: shapes,
      perspective: json['persp'] is Map
          ? PerspectiveGrid.fromJson((json['persp'] as Map).cast<String, dynamic>())
          : null,
    );
  }
}
