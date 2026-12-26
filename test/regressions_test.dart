import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sketchcad/core/commands.dart';
import 'package:sketchcad/core/document.dart';
import 'package:sketchcad/core/exporters.dart';
import 'package:sketchcad/core/file_service.dart';
import 'package:sketchcad/core/geometry.dart';
import 'package:sketchcad/core/import_dxf.dart';
import 'package:sketchcad/core/library.dart';
import 'package:sketchcad/core/settings.dart';
import 'package:sketchcad/core/units.dart';
import 'package:sketchcad/editor/document_files.dart';
import 'package:sketchcad/editor/editor_controller.dart';

/// Erros achados na revisão geral de dezembro de 2026, um teste para cada.

EditorController makeController([List<Shape> shapes = const []]) =>
    EditorController(SketchDocument(id: 'd', name: 't', unit: LengthUnit.mm, shapes: [...shapes]))
      ..scale = 0.1
      ..snapGrid = false
      ..snapEndpoint = false
      ..snapMidpoint = false
      ..snapCenter = false
      ..snapIntersection = false;

const line1 = LineShape(id: 'l1', layer: 0, a: Vec2(0, 0), b: Vec2(1000, 0));
const circle1 = CircleShape(id: 'c1', layer: 0, center: Vec2(0, 0), radius: 500);

Matcher near(Vec2 p, [double tolerance = 1e-6]) =>
    predicate<Vec2>((v) => v.distanceTo(p) < tolerance, 'perto de (${p.x}, ${p.y})');

ExportContext export(
  List<Shape> shapes, {
  LengthUnit unit = LengthUnit.mm,
  List<Layer>? layers,
  String Function(int)? layerName,
  String dimText = '100',
}) =>
    ExportContext(
      doc: SketchDocument(id: 'a', name: 'T', unit: unit, shapes: shapes, layers: layers),
      options: ExportOptions(unit: unit),
      layerName: layerName ?? (i) => 'Camada ${i + 1}',
      dimText: (_) => dimText,
    );

Uint8List bytesOf(String s) => Uint8List.fromList(utf8.encode(s));

/// Arquivos na memória; cada gravação só termina quando o teste manda.
class SlowFiles implements FileService {
  final writes = <(String, String)>[];
  final waiting = <Completer<void>>[];
  String? saveAnswer;

  @override
  bool get canLinkFiles => true;

  @override
  Future<PickedFile?> pickOpen() async => null;

  @override
  Future<String?> pickSave({
    required String fileName,
    required List<String> extensions,
    required Uint8List bytes,
    String? dialogTitle,
  }) async =>
      saveAnswer;

  @override
  Future<void> writeFile(String path, Uint8List bytes) {
    writes.add((path, utf8.decode(bytes)));
    waiting.add(Completer<void>());
    return waiting.last.future;
  }

  @override
  Future<Uint8List?> readFile(String path) async => null;
}

void main() {
  group('desenho', () {
    test('arrastar o retângulo com o Ortogonal ligado cria o retângulo', () {
      final c = makeController()
        ..ortho = true
        ..setTool(Tool.rect)
        ..startDraw(const Vec2(0, 0))
        ..updateDraw(const Vec2(1000, 600))
        ..endDraw();
      final rect = c.document.shapes.single as RectShape;
      expect((rect.width, rect.height), (1000, 600));
    });

    test('duas cotas seguidas são objetos separados', () {
      final c = makeController()..setDimKind(DimKind.aligned);
      for (final y in [0.0, 2000.0]) {
        c
          ..clickAt(Vec2(0, y))
          ..clickAt(Vec2(1000, y))
          ..clickAt(Vec2(500, y + 300));
      }
      expect({for (final s in c.document.shapes) s.id}, hasLength(2));
      c
        ..select(c.document.shapes.first.id)
        ..deleteSelected();
      expect(c.document.shapes, hasLength(1));
    });

    test('linha por cliques depois de uma linha arrastada não repete a identificação', () {
      final c = makeController()
        ..setTool(Tool.line)
        ..startDraw(const Vec2(0, 0))
        ..updateDraw(const Vec2(1000, 0))
        ..endDraw()
        ..clickAt(const Vec2(0, 500))
        ..clickAt(const Vec2(1000, 500));
      expect({for (final s in c.document.shapes) s.id}, hasLength(2));
    });

    test('desenho salvo com identificações repetidas é consertado ao abrir', () {
      final doc = SketchDocument(
        id: 'd',
        name: 't',
        unit: LengthUnit.mm,
        shapes: [line1, line1.translated(const Vec2(0, 100))],
      );
      final back = SketchDocument.fromJson(doc.toJson());
      expect({for (final s in back.shapes) s.id}, hasLength(2));
      expect(back.shapes.first.id, 'l1');
    });

    test('com o Ortogonal, a prévia da cota mostra o que vai ser criado', () {
      final c = makeController()
        ..ortho = true
        ..setDimKind(DimKind.aligned)
        ..clickAt(const Vec2(0, 0))
        ..setCursor(const Vec2(1000, 400));
      expect((c.draft! as LineShape).b, near(const Vec2(1000, 400)));
    });

    test('arco pelo centro com o Ortogonal faz 90 graus', () {
      final c = makeController()
        ..ortho = true
        ..setTool(Tool.arc)
        ..setArcByCenter(true)
        ..clickAt(const Vec2(0, 0))
        ..clickAt(const Vec2(500, 20))
        ..clickAt(const Vec2(30, -800));
      expect((c.document.shapes.single as ArcShape).sweep, closeTo(math.pi / 2, 1e-9));
    });

    test('alça que faria o objeto sumir é ignorada', () {
      final c = makeController([circle1])
        ..select('c1')
        ..beginHandleDrag(circle1.handles.indexWhere((h) => h.distanceTo(circle1.center) > 1))
        ..dragHandle(const Vec2(300, 0))
        ..dragHandle(const Vec2(0, 0))
        ..endMove();
      expect((c.document.shapes.single as CircleShape).radius, 300);
    });
  });

  group('operação em andamento', () {
    test('offset não copia um objeto que foi apagado', () {
      final c = makeController([line1])
        ..select('l1')
        ..startOffset()
        ..deleteSelected()
        ..clickAt(const Vec2(500, 300));
      expect(c.document.shapes, isEmpty);
      expect(c.pickedShape, isNull);
    });

    test('desfazer durante o offset larga o objeto que sumiu', () {
      final c = makeController()
        ..addShape(line1)
        ..startOffset()
        ..undo()
        ..clickAt(const Vec2(500, 300));
      expect(c.document.shapes, isEmpty);
    });

    test('mover depois de apagar a seleção pede uma seleção nova', () {
      final c = makeController([line1])
        ..select('l1')
        ..setTool(Tool.move)
        ..clickAt(const Vec2(0, 0))
        ..setCursor(const Vec2(100, 100))
        ..deleteSelected();
      expect(c.transformPicking, isTrue);
      expect(c.transformBase, isNull);
      expect(c.transformPreview, isEmpty);
    });

    test('a distância digitada segue a direção mesmo com o mouse fora do desenho', () {
      final c = makeController([line1])
        ..select('l1')
        ..setTool(Tool.move)
        ..clickAt(const Vec2(0, 0))
        ..setCursor(const Vec2(0, 700))
        ..setCursor(null)
        ..runCommand('250');
      expect((c.document.shapes.single as LineShape).a, near(const Vec2(0, 250)));
    });

    test('colar depois de excluir a camada usa uma camada que existe', () {
      final c = makeController([line1.onLayer(2)])
        ..select('l1')
        ..copySelection()
        ..removeLayer(2)
        ..startPaste()
        ..clickAt(const Vec2(0, 0));
      expect(c.document.shapes.single.layer, lessThan(c.document.layerCount));
      expect(c.document.visibleShapes, hasLength(1));
    });

    test('colar depois de desfazer a camada nova usa uma camada que existe', () {
      final c = makeController()
        ..addLayer()
        ..addShape(line1.onLayer(3))
        ..copySelection()
        ..undo()
        ..undo()
        ..startPaste()
        ..clickAt(const Vec2(0, 0));
      expect(c.document.visibleShapes, hasLength(1));
    });
  });

  test('comandos aceitam o nome com ou sem acento', () {
    expect(parseCommand('retângulo')?.def.id, CommandId.rect);
    expect(parseCommand('retangulo')?.def.id, CommandId.rect);
    expect(parseCommand('círculo')?.def.id, CommandId.circle);
  });

  group('cruzamentos com arco', () {
    const arc = ArcShape(id: 'a', layer: 0, center: Vec2(0, 0), radius: 1000, start: 0, end: 2);

    test('a linha cruza no ponto exato', () {
      const line = LineShape(id: 'l', layer: 0, a: Vec2(613, 0), b: Vec2(613, -2000));
      final p = shapeIntersections(arc, line).single;
      expect(p.distanceTo(const Vec2(0, 0)), closeTo(1000, 1e-6));
    });

    test('só vale o trecho desenhado do arco', () {
      const line = LineShape(id: 'l', layer: 0, a: Vec2(613, 0), b: Vec2(613, 2000));
      expect(shapeIntersections(arc, line), isEmpty);
      const other = CircleShape(id: 'c', layer: 0, center: Vec2(1000, 0), radius: 1000);
      expect(shapeIntersections(other, arc), hasLength(1));
    });
  });

  group('exportar e importar', () {
    test('arco de volta completa aparece no SVG', () {
      const full = ArcShape(id: 'a', layer: 0, center: Vec2(0, 0), radius: 50, start: 1, end: 1);
      expect(buildSvg(export([full])), contains('<circle'));
    });

    test('DXF em metros volta com o tamanho e a precisão de origem', () {
      const line = LineShape(id: 'l', layer: 0, a: Vec2(0, 0), b: Vec2(1234.5678, 0));
      for (final unit in LengthUnit.values) {
        final back = importDxf(bytesOf(buildDxf(export([line], unit: unit))));
        expect((back.document.shapes.single as LineShape).b, near(const Vec2(1234.5678, 0), 2e-3));
        expect(back.document.unit, unit);
      }
    });

    test('DXF guarda os símbolos e tira os acentos do texto da cota', () {
      const dim = DimensionShape(
        id: 'd',
        layer: 0,
        dimKind: DimKind.aligned,
        p1: Vec2(0, 0),
        p2: Vec2(100, 0),
        place: Vec2(0, 30),
      );
      expect(buildDxf(export([dim], dimText: 'Ø 50 ±1 vão')), contains('\n%%c 50 %%p1 vao\n'));
    });

    test('camadas que só mudam nas maiúsculas não se juntam no DXF', () {
      final dxf = buildDxf(export(
        [line1, line1.onLayer(1)],
        layers: [Layer(name: 'Parede'), Layer(name: 'PAREDE')],
        layerName: (i) => ['Parede', 'PAREDE'][i],
      ));
      expect(importDxf(bytesOf(dxf)).document.layerCount, 2);
      final names = {
        for (final l in importDxf(bytesOf(dxf)).document.layers) l.name!.toUpperCase(),
      };
      expect(names, hasLength(2));
    });

    test('DXF com linhas em branco no fim abre', () {
      final dxf = buildDxf(export([line1]));
      expect(importDxf(bytesOf('$dxf\n\n\n\n')).imported, 1);
    });

    test('DXF antigo do Windows mantém os acentos das camadas', () {
      const dxf = '0\nSECTION\n2\nENTITIES\n0\nLINE\n8\nMobiliário\n'
          '10\n0\n20\n0\n11\n5\n21\n5\n0\nENDSEC\n0\nEOF\n';
      final result = importDxf(Uint8List.fromList(latin1.encode(dxf)));
      expect(result.document.layers.single.name, 'Mobiliário');
    });
  });

  group('biblioteca e arquivo ligado', () {
    late LibraryController library;
    late SettingsController settings;
    late SlowFiles files;
    late EditorController controller;
    late DocumentFiles docs;
    final events = <FileEvent>[];

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      library = LibraryController(prefs)..load();
      settings = SettingsController(prefs)..load();
      files = SlowFiles();
      events.clear();
      final doc = library.importDocument(
        SketchDocument(id: 'x', name: 't', unit: LengthUnit.mm),
        path: '/a.skcad',
      );
      controller = EditorController(doc, onChanged: () => docs.documentChanged());
      docs = DocumentFiles(
        controller: controller,
        library: library,
        settings: settings,
        files: files,
        onEvent: (e, [_]) => events.add(e),
        layerName: (i) => '$i',
        dimText: (_) => '',
        autosaveDelay: const Duration(milliseconds: 1),
      );
    });

    Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 10));

    test('mudança feita durante a gravação também vai para o arquivo', () async {
      controller.addShape(line1);
      await tick();
      expect(files.writes, hasLength(1));
      controller.addShape(circle1);
      await tick();
      files.waiting.first.complete();
      await tick();
      expect(files.writes, hasLength(2));
      expect(files.writes.last.$2, contains('circle'));
      expect(docs.unsavedToFile, isTrue);
      files.waiting.last.complete();
      await tick();
      expect(docs.unsavedToFile, isFalse);
      docs.dispose();
    });

    test('fechar o desenho durante a gravação não perde a última mudança', () async {
      controller.addShape(line1);
      await tick();
      controller.addShape(circle1);
      docs.dispose();
      files.waiting.first.complete();
      await tick();
      expect(files.writes.last.$2, contains('circle'));
      expect(events, isEmpty);
    });

    test('cancelar o Salvar como mantém o salvamento automático', () async {
      controller.addShape(line1);
      await docs.saveAs();
      await tick();
      expect(files.writes, hasLength(1));
      docs.dispose();
    });

    test('salvar sobre o arquivo de outro desenho desliga o outro', () async {
      final other = library.importDocument(
        SketchDocument(id: 'y', name: 'o', unit: LengthUnit.mm),
        path: '/b.skcad',
      );
      files.saveAnswer = '/b.skcad';
      await docs.saveAs();
      expect(library.itemById(other.id)!.path, isNull);
      expect(library.itemById(controller.document.id)!.path, '/b.skcad');
      docs.dispose();
    });

    test('um item estragado não apaga a lista de desenhos', () async {
      final good = library.items.single.toJson();
      SharedPreferences.setMockInitialValues({
        'library.items': jsonEncode([
          {'id': 3},
          good,
        ]),
      });
      final reopened = LibraryController(await SharedPreferences.getInstance())..load();
      expect(reopened.items, hasLength(1));
      docs.dispose();
    });
  });
}
