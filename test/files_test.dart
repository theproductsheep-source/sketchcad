import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sketchcad/core/document.dart';
import 'package:sketchcad/core/exporters.dart';
import 'package:sketchcad/core/geometry.dart';
import 'package:sketchcad/core/import_dxf.dart';
import 'package:sketchcad/core/skcad_file.dart';
import 'package:sketchcad/core/units.dart';

SketchDocument sample() => SketchDocument(
      id: 'a',
      name: 'Teste',
      unit: LengthUnit.cm,
      shapes: [
        LineShape(id: '1', layer: 0, a: const Vec2(0, 0), b: const Vec2(100, 0)),
        RectShape(id: '2', layer: 1, origin: const Vec2(10, 10), width: 50, height: 30),
        CircleShape(id: '3', layer: 2, center: const Vec2(200, 100), radius: 40),
        ArcShape(id: '4', layer: 0, center: const Vec2(0, 0), radius: 50, start: 0, end: 1.5),
        PolylineShape(
          id: '5',
          layer: 0,
          points: const [Vec2(0, 0), Vec2(30, 10), Vec2(40, 50)],
          closed: true,
        ),
        DimensionShape(
          id: '6',
          layer: 2,
          dimKind: DimKind.aligned,
          p1: const Vec2(0, 0),
          p2: const Vec2(100, 0),
          place: const Vec2(50, -30),
        ),
      ],
    );

ExportContext ctx(SketchDocument doc, ExportOptions o) => ExportContext(
      doc: doc,
      options: o,
      layerName: (i) => 'Camada ${i + 1}',
      dimText: (d) => '100',
    );

void main() {
  group('.skcad', () {
    test('ida e volta preserva o desenho', () {
      final doc = sample();
      final text = encodeSkcad(doc);
      expect(text, contains('"format": "skcad"'));
      final back = decodeSkcad(text);
      expect(back.name, 'Teste');
      expect(back.unit, LengthUnit.cm);
      expect(back.shapes.length, doc.shapes.length);
      expect(back.shapes.map((s) => s.kind).toList(), doc.shapes.map((s) => s.kind).toList());
    });

    test('rejeita arquivos que não são do SketchCAD', () {
      expect(() => decodeSkcad('não é json'), throwsA(isA<SkcadException>()));
      expect(() => decodeSkcad('[1,2]'), throwsA(isA<SkcadException>()));
      expect(() => decodeSkcad('{"a":1}'), throwsA(isA<SkcadException>()));
    });
  });

  group('exportação', () {
    test('SVG tem um grupo por camada e todos os objetos', () {
      final svg = buildSvg(ctx(sample(), const ExportOptions(format: ExportFormat.svg)));
      expect(svg, startsWith('<?xml'));
      expect(svg, contains('<line'));
      expect(svg, contains('<rect'));
      expect(svg, contains('<circle'));
      expect(svg, contains('<polygon'));
      expect(svg, contains('<path'));
      expect(svg, contains('<text'));
      expect('<g id='.allMatches(svg).length, 3);
    });

    test('SVG sem cotas não tem texto', () {
      final svg = buildSvg(ctx(
        sample(),
        const ExportOptions(format: ExportFormat.svg, includeDimensions: false),
      ));
      expect(svg, isNot(contains('<text')));
    });

    test('só a seleção exporta apenas os objetos escolhidos', () {
      final c = ExportContext(
        doc: sample(),
        options: const ExportOptions(onlySelection: true),
        layerName: (i) => 'C$i',
        dimText: (d) => '1',
        selection: {'3'},
      );
      expect(c.shapes.length, 1);
      expect(c.shapes.single.id, '3');
    });

    test('DXF R12 tem seções, entidades e termina com EOF', () {
      final dxf = buildDxf(ctx(sample(), const ExportOptions()));
      final lines = const LineSplitter().convert(dxf).map((e) => e.trim()).toList();
      expect(lines.take(4).toList(), ['999', 'SketchCAD units=mm', '0', 'SECTION']);
      expect(lines.last, 'EOF');
      for (final e in ['LINE', 'CIRCLE', 'ARC', 'POLYLINE', 'VERTEX', 'SEQEND', 'TEXT']) {
        expect(lines, contains(e), reason: e);
      }
      expect(dxf, contains('AC1009'));
    });

    test('DXF inverte o eixo Y', () {
      final doc = SketchDocument(
        id: 'a',
        name: 'x',
        unit: LengthUnit.mm,
        shapes: [LineShape(id: '1', layer: 0, a: const Vec2(0, 10), b: const Vec2(5, 20))],
      );
      final dxf = buildDxf(ctx(doc, const ExportOptions()));
      final lines = const LineSplitter().convert(dxf).map((e) => e.trim()).toList();
      final i = lines.indexOf('LINE');
      expect(lines.sublist(i, i + 20), containsAllInOrder(['20', '-10']));
    });

    test('unidade do DXF converte os valores', () {
      final doc = SketchDocument(
        id: 'a',
        name: 'x',
        unit: LengthUnit.mm,
        shapes: [CircleShape(id: '1', layer: 0, center: const Vec2(0, 0), radius: 1000)],
      );
      final dxf = buildDxf(ctx(doc, const ExportOptions(unit: LengthUnit.m)));
      final lines = const LineSplitter().convert(dxf).map((e) => e.trim()).toList();
      final i = lines.indexOf('CIRCLE');
      final r = lines.indexOf('40', i);
      expect(lines[r + 1], '1');
    });
  });

  group('importar DXF', () {
    test('ida e volta com o exportador mantém o que é suportado', () {
      final doc = sample();
      final dxf = buildDxf(ctx(doc, const ExportOptions(includeDimensions: false)));
      final result = importDxf(Uint8List.fromList(utf8.encode(dxf)), name: 'volta');
      expect(result.imported, 5);
      final kinds = result.document.shapes.map((s) => s.kind).toSet();
      expect(kinds, containsAll(['line', 'circle', 'arc', 'poly']));
      final circle = result.document.shapes.whereType<CircleShape>().single;
      expect(circle.center.x, closeTo(200, 1e-6));
      expect(circle.center.y, closeTo(100, 1e-6));
      expect(circle.radius, closeTo(40, 1e-6));
    });

    test('conta o que ignora e rejeita DXF binário', () {
      const text = '0\nSECTION\n2\nENTITIES\n0\nTEXT\n8\n0\n0\nHATCH\n8\n0\n0\nENDSEC\n0\nEOF\n';
      final result = importDxf(Uint8List.fromList(utf8.encode(text)));
      expect(result.imported, 0);
      expect(result.skipped, {'TEXT': 1, 'HATCH': 1});
      final bin = Uint8List.fromList(utf8.encode('AutoCAD Binary DXF\r\n\x1a\x00'));
      expect(() => importDxf(bin), throwsA(isA<DxfException>()));
    });
  });
}
