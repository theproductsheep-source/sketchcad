import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'document.dart';
import 'exporters.dart' show dxfUnitComment;
import 'geometry.dart';
import 'units.dart';

/// Erro ao ler um arquivo DXF.
class DxfException implements Exception {
  const DxfException(this.message);

  final String message;

  @override
  String toString() => 'DxfException: $message';
}

/// Resultado da importação: o desenho e o que ficou de fora.
class DxfImportResult {
  const DxfImportResult({required this.document, required this.imported, required this.skipped});

  final SketchDocument document;

  /// Quantos objetos entraram no desenho.
  final int imported;

  /// Tipos de entidade ignorados e quantas havia de cada (por exemplo
  /// `{'TEXT': 3, 'HATCH': 1}`).
  final Map<String, int> skipped;

  int get skippedCount => skipped.values.fold(0, (a, b) => a + b);
}

class _Group {
  const _Group(this.code, this.value);

  final int code;
  final String value;
}

/// UTF-8 ou, nos arquivos antigos do Windows, Latin-1.
String _decodeText(Uint8List bytes) {
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return latin1.decode(bytes);
  }
}

/// Lê um DXF de texto (qualquer versão) e traz linha, círculo, arco e
/// polilinha, com as camadas. Textos, blocos, hachuras, cotas e curvas
/// complexas são contados em [DxfImportResult.skipped].
DxfImportResult importDxf(Uint8List bytes, {String name = 'dxf'}) {
  if (bytes.length >= 22 && utf8.decode(bytes.sublist(0, 22), allowMalformed: true).startsWith('AutoCAD Binary DXF')) {
    throw const DxfException('DXF binário não é suportado. Salve o arquivo como DXF de texto (ASCII).');
  }
  final lines = const LineSplitter().convert(_decodeText(bytes));
  final groups = <_Group>[];
  for (var i = 0; i + 1 < lines.length; i += 2) {
    final code = int.tryParse(lines[i].trim());
    if (code == null && lines.skip(i).every((s) => s.trim().isEmpty)) break;
    if (code == null) throw const DxfException('O arquivo não parece um DXF de texto válido.');
    final value = lines[i + 1].trim();
    if (code == 0 && value == 'EOF') break; // o que vem depois não é do desenho
    groups.add(_Group(code, value));
  }
  if (groups.isEmpty) throw const DxfException('O arquivo DXF está vazio.');

  // Unidade do desenho ($INSUNITS) -> fator para milímetros.
  var insUnits = 4;
  for (var i = 0; i < groups.length - 1; i++) {
    if (groups[i].code == 9 && groups[i].value == r'$INSUNITS') {
      insUnits = int.tryParse(groups[i + 1].value) ?? 4;
      break;
    }
  }
  // Os arquivos exportados pelo SketchCAD guardam a unidade num comentário.
  for (final g in groups.take(5)) {
    if (g.code != 999 || !g.value.startsWith(dxfUnitComment)) continue;
    insUnits = switch (g.value.substring(dxfUnitComment.length)) { 'cm' => 5, 'm' => 6, _ => 4 };
  }
  final (factor, unit) = switch (insUnits) {
    1 => (25.4, LengthUnit.mm),
    2 => (304.8, LengthUnit.m),
    5 => (10.0, LengthUnit.cm),
    6 => (1000.0, LengthUnit.m),
    _ => (1.0, LengthUnit.mm),
  };

  // Localiza a seção ENTITIES.
  var start = -1;
  for (var i = 0; i < groups.length - 1; i++) {
    if (groups[i].code == 0 && groups[i].value == 'SECTION' &&
        groups[i + 1].code == 2 && groups[i + 1].value == 'ENTITIES') {
      start = i + 2;
      break;
    }
  }
  if (start < 0) throw const DxfException('O arquivo DXF não tem a seção de objetos (ENTITIES).');

  // Divide em entidades (cada uma começa num grupo de código 0).
  final entities = <(String, List<_Group>)>[];
  String? type;
  var body = <_Group>[];
  for (var i = start; i < groups.length; i++) {
    final gr = groups[i];
    if (gr.code == 0) {
      if (type != null) entities.add((type, body));
      if (gr.value == 'ENDSEC') {
        type = null;
        break;
      }
      type = gr.value;
      body = [];
    } else {
      body.add(gr);
    }
  }
  if (type != null) entities.add((type, body));

  final layerIndex = <String, int>{};
  final layers = <Layer>[];
  int layerFor(String layerKey) => layerIndex.putIfAbsent(layerKey.toUpperCase(), () {
        layers.add(Layer(name: layerKey == '0' ? null : layerKey));
        return layers.length - 1;
      });

  final shapes = <Shape>[];
  final skipped = <String, int>{};
  void skip(String key) => skipped[key] = (skipped[key] ?? 0) + 1;

  double? val(List<_Group> g, int code) {
    for (final e in g) {
      if (e.code == code) return double.tryParse(e.value);
    }
    return null;
  }

  String layerName(List<_Group> g) {
    for (final e in g) {
      if (e.code == 8) return e.value.isEmpty ? '0' : e.value;
    }
    return '0';
  }

  Vec2 pt(double px, double py) => Vec2(px * factor, -py * factor);

  for (var i = 0; i < entities.length; i++) {
    final (kind, g) = entities[i];
    switch (kind) {
      case 'LINE':
        final x1 = val(g, 10), y1 = val(g, 20), x2 = val(g, 11), y2 = val(g, 21);
        if (x1 == null || y1 == null || x2 == null || y2 == null) {
          skip('LINE');
          break;
        }
        shapes.add(LineShape(
          id: newId(),
          layer: layerFor(layerName(g)),
          a: pt(x1, y1),
          b: pt(x2, y2),
        ));
      case 'CIRCLE':
        final cx = val(g, 10), cy = val(g, 20), r = val(g, 40);
        if (cx == null || cy == null || r == null || r <= 0) {
          skip('CIRCLE');
          break;
        }
        shapes.add(CircleShape(
          id: newId(),
          layer: layerFor(layerName(g)),
          center: pt(cx, cy),
          radius: r * factor,
        ));
      case 'ARC':
        final cx = val(g, 10), cy = val(g, 20), r = val(g, 40);
        final a0 = val(g, 50), a1 = val(g, 51);
        if (cx == null || cy == null || r == null || r <= 0 || a0 == null || a1 == null) {
          skip('ARC');
          break;
        }
        shapes.add(ArcShape(
          id: newId(),
          layer: layerFor(layerName(g)),
          center: pt(cx, cy),
          radius: r * factor,
          start: normalizeAngle(a0 * math.pi / 180),
          end: normalizeAngle(a1 * math.pi / 180),
        ));
      case 'LWPOLYLINE':
        final pts = <Vec2>[];
        double? px;
        var bulge = false;
        var closed = false;
        for (final e in g) {
          if (e.code == 70) closed = ((int.tryParse(e.value) ?? 0) & 1) == 1;
          if (e.code == 10) px = double.tryParse(e.value);
          if (e.code == 20 && px != null) {
            final py = double.tryParse(e.value);
            if (py != null) pts.add(pt(px, py));
            px = null;
          }
          if (e.code == 42 && (double.tryParse(e.value) ?? 0).abs() > 1e-9) bulge = true;
        }
        if (pts.length < 2) {
          skip('LWPOLYLINE');
          break;
        }
        if (bulge) skip('bulge');
        shapes.add(PolylineShape(
          id: newId(),
          layer: layerFor(layerName(g)),
          points: pts,
          closed: closed && pts.length >= 3,
        ));
      case 'POLYLINE':
        // Os vértices vêm nas entidades VERTEX seguintes, até o SEQEND.
        final pts = <Vec2>[];
        var closed = false;
        for (final e in g) {
          if (e.code == 70) closed = ((int.tryParse(e.value) ?? 0) & 1) == 1;
        }
        final layer = layerName(g);
        var j = i + 1;
        var bulge = false;
        while (j < entities.length && entities[j].$1 == 'VERTEX') {
          final vx = val(entities[j].$2, 10), vy = val(entities[j].$2, 20);
          if (vx != null && vy != null) pts.add(pt(vx, vy));
          if ((val(entities[j].$2, 42) ?? 0).abs() > 1e-9) bulge = true;
          j++;
        }
        if (j < entities.length && entities[j].$1 == 'SEQEND') j++;
        i = j - 1;
        if (pts.length < 2) {
          skip('POLYLINE');
          break;
        }
        if (bulge) skip('bulge');
        shapes.add(PolylineShape(
          id: newId(),
          layer: layerFor(layer),
          points: pts,
          closed: closed && pts.length >= 3,
        ));
      case 'VERTEX' || 'SEQEND':
        break;
      default:
        skip(kind);
    }
  }

  final doc = SketchDocument(
    id: 'imported',
    name: name,
    unit: unit,
    shapes: shapes,
    layers: layers.isEmpty ? null : layers,
  );
  return DxfImportResult(document: doc, imported: shapes.length, skipped: skipped);
}
