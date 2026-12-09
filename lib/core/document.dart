import 'geometry.dart';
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

/// Um desenho: objetos, unidade de exibição, área de trabalho e visibilidade
/// das camadas. É salvo como JSON (formato nativo `.skcad`).
class SketchDocument {
  SketchDocument({
    required this.id,
    required this.name,
    required this.unit,
    this.page = PageSize.unlimited,
    List<Shape>? shapes,
    List<bool>? layerVisible,
  })  : shapes = shapes ?? [],
        layerVisible = _normalizeLayers(layerVisible);

  static const layerCount = 3;
  static const formatVersion = 1;

  final String id;
  String name;
  LengthUnit unit;
  PageSize page;
  List<Shape> shapes;
  List<bool> layerVisible;

  static List<bool> _normalizeLayers(List<bool>? v) {
    final out = List<bool>.filled(layerCount, true);
    if (v != null) {
      for (var i = 0; i < layerCount && i < v.length; i++) {
        out[i] = v[i];
      }
    }
    return out;
  }

  Iterable<Shape> get visibleShapes =>
      shapes.where((s) => s.layer >= 0 && s.layer < layerCount && layerVisible[s.layer]);

  /// Caixa envolvente de todos os objetos visíveis, ou null se não houver.
  BBox? get contentBounds {
    BBox? box;
    for (final s in visibleShapes) {
      box = box == null ? s.bounds : box.union(s.bounds);
    }
    return box;
  }

  Map<String, dynamic> toJson() => {
        'version': formatVersion,
        'id': id,
        'name': name,
        'unit': unit.name,
        'page': page.name,
        'layers': layerVisible,
        'shapes': shapes.map((s) => s.toJson()).toList(),
      };

  factory SketchDocument.fromJson(Map<String, dynamic> json) => SketchDocument(
        id: json['id'] as String,
        name: json['name'] as String,
        unit: LengthUnit.fromName(json['unit'] as String?),
        page: PageSize.fromName(json['page'] as String?),
        layerVisible: (json['layers'] as List?)?.cast<bool>(),
        shapes: ((json['shapes'] as List?) ?? const [])
            .map((e) => Shape.fromJson((e as Map).cast<String, dynamic>()))
            .toList(),
      );
}
