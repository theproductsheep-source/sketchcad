import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:sketchcad/core/commands.dart';
import 'package:sketchcad/core/document.dart';
import 'package:sketchcad/core/exporters.dart';
import 'package:sketchcad/core/geometry.dart';
import 'package:sketchcad/core/offset.dart';
import 'package:sketchcad/core/units.dart';
import 'package:sketchcad/editor/editor_controller.dart';

EditorController makeController() {
  final doc = SketchDocument(id: 'd', name: 't', unit: LengthUnit.mm);
  return EditorController(doc)
    ..scale = 0.1
    ..snapGrid = false
    ..snapEndpoint = false
    ..snapMidpoint = false
    ..snapCenter = false
    ..snapIntersection = false;
}

const style = ShapeStyle();

Matcher near(Vec2 p) => predicate<Vec2>(
      (v) => v.distanceTo(p) < 1e-6,
      'perto de (${p.x}, ${p.y})',
    );

LineShape line(String id, Vec2 a, Vec2 b) => LineShape(id: id, layer: 0, style: style, a: a, b: b);

void main() {
  group('transformações', () {
    test('girar 90 graus é anti-horário na tela (Y para baixo)', () {
      final t = Transform2D.rotate(const Vec2(0, 0), math.pi / 2);
      expect(t.apply(const Vec2(100, 0)), near(const Vec2(0, -100)));
    });

    test('espelhar pelo eixo vertical troca o lado e inverte arcos', () {
      final t = Transform2D.mirror(const Vec2(0, 0), const Vec2(0, 100));
      expect(t.apply(const Vec2(30, 10)), near(const Vec2(-30, 10)));
      final arc = ArcShape(
        id: 'a',
        layer: 0,
        style: style,
        center: const Vec2(50, 0),
        radius: 10,
        start: 0,
        end: math.pi / 2,
      );
      final m = arc.transformed(t) as ArcShape;
      expect(m.center, near(const Vec2(-50, 0)));
      expect(m.endpoints.toSet().length, 2);
      // As pontas do arco espelhado são as pontas espelhadas do original.
      for (final p in arc.endpoints) {
        expect(m.endpoints.any((q) => q.distanceTo(t.apply(p)) < 1e-6), isTrue);
      }
    });

    test('escalar muda o raio e a posição a partir do ponto base', () {
      final c = CircleShape(id: 'c', layer: 0, style: style, center: const Vec2(10, 0), radius: 5);
      final s = c.transformed(Transform2D.scaleAbout(const Vec2(0, 0), 2)) as CircleShape;
      expect(s.center, near(const Vec2(20, 0)));
      expect(s.radius, closeTo(10, 1e-9));
    });

    test('o retângulo gira sem virar polilinha e guarda o ângulo', () {
      final r = RectShape(
        id: 'r',
        layer: 0,
        style: style,
        origin: const Vec2(0, 0),
        width: 200,
        height: 100,
      );
      final t = Transform2D.rotate(const Vec2(0, 0), math.pi / 2);
      final g = r.transformed(t) as RectShape;
      expect(g.isRotated, isTrue);
      expect(g.angleDegrees, closeTo(90, 1e-9));
      expect(g.width, 200);
      for (final p in r.corners) {
        expect(g.corners.any((q) => q.distanceTo(t.apply(p)) < 1e-6), isTrue);
      }
      // Salvo e lido de volta, continua girado.
      final back = Shape.fromJson(g.toJson()) as RectShape;
      expect(back.angle, closeTo(g.angle, 1e-12));
      expect(back.corners.first, near(g.corners.first));
    });

    test('o retângulo espelhado ocupa os cantos espelhados', () {
      final r = RectShape(
        id: 'r',
        layer: 0,
        style: style,
        origin: const Vec2(10, 10),
        width: 40,
        height: 20,
        angle: 0.3,
      );
      final t = Transform2D.mirror(const Vec2(0, 0), const Vec2(100, 30));
      final m = r.transformed(t) as RectShape;
      for (final p in r.corners) {
        expect(m.corners.any((q) => q.distanceTo(t.apply(p)) < 1e-6), isTrue);
      }
    });

    test('cota horizontal girada 45 graus vira cota alinhada com o mesmo valor', () {
      final d = DimensionShape(
        id: 'd',
        layer: 0,
        style: style,
        dimKind: DimKind.horizontal,
        p1: const Vec2(0, 0),
        p2: const Vec2(100, 50),
        place: const Vec2(50, -20),
      );
      final g = d.transformed(Transform2D.rotate(const Vec2(0, 0), math.pi / 4)) as DimensionShape;
      expect(g.dimKind, DimKind.aligned);
      expect(g.value, closeTo(d.value, 1e-6));
      final q = d.transformed(Transform2D.rotate(const Vec2(0, 0), math.pi / 2)) as DimensionShape;
      expect(q.dimKind, DimKind.vertical);
      expect(q.value, closeTo(d.value, 1e-6));
    });

    test('offset de retângulo girado mantém o ângulo', () {
      final r = RectShape(
        id: 'r',
        layer: 0,
        style: style,
        origin: const Vec2(0, 0),
        width: 100,
        height: 50,
        angle: math.pi / 6,
      );
      final res = offsetShape(r, 10, r.center, id: 'n');
      final o = res.shape as RectShape;
      expect(o.angle, closeTo(r.angle, 1e-12));
      expect(o.width, closeTo(80, 1e-9));
      expect(o.center, near(r.center));
    });

    test('SVG e DXF exportam o retângulo girado pelos cantos', () {
      final r = RectShape(
        id: 'r',
        layer: 0,
        style: style,
        origin: const Vec2(0, 0),
        width: 100,
        height: 50,
        angle: math.pi / 6,
      );
      final doc = SketchDocument(id: 'x', name: 'x', unit: LengthUnit.mm)..shapes = [r];
      ExportContext ctx(ExportFormat f) => ExportContext(
            doc: doc,
            options: ExportOptions(format: f),
            layerName: (i) => 'C$i',
            dimText: (d) => '',
          );
      expect(buildSvg(ctx(ExportFormat.svg)), contains('<polygon'));
      final dxf = buildDxf(ctx(ExportFormat.dxf));
      final corner = r.corners[1];
      expect(dxf, contains(fmtNum(corner.x, 6)));
    });
  });

  group('ferramentas de modificação', () {
    EditorController withLine() {
      final c = makeController();
      c.addShape(line('l1', const Vec2(0, 0), const Vec2(100, 0)));
      return c;
    }

    test('mover por dois cliques', () {
      final c = withLine()..setTool(Tool.move);
      expect(c.transformPicking, isFalse);
      c.clickAt(const Vec2(0, 0));
      c.setCursor(const Vec2(50, 50));
      expect(c.transformPreview, hasLength(1));
      c.clickAt(const Vec2(50, 50));
      final l = c.document.shapes.single as LineShape;
      expect(l.a, near(const Vec2(50, 50)));
      expect(c.tool, Tool.select);
      c.undo();
      expect((c.document.shapes.single as LineShape).a, near(const Vec2(0, 0)));
    });

    test('mover sem seleção pede os objetos e Enter', () {
      final c = withLine()..clearSelection();
      c.setTool(Tool.move);
      expect(c.transformPicking, isTrue);
      expect(c.hint, ToolHint.xfPick);
      expect(c.confirmTransformPick(), isTrue);
      expect(c.notice, Notice.nothingSelected);
      c.clickAt(const Vec2(50, 0));
      expect(c.selectionCount, 1);
      c.confirmTransformPick();
      expect(c.transformPicking, isFalse);
      expect(c.hint, ToolHint.xfBase);
    });

    test('copiar repete até o Esc a partir do mesmo ponto base', () {
      final c = withLine()..setTool(Tool.copy);
      c.clickAt(const Vec2(0, 0));
      c.clickAt(const Vec2(0, 100));
      c.clickAt(const Vec2(0, 200));
      expect(c.document.shapes, hasLength(3));
      expect(c.tool, Tool.copy);
      expect(c.cancelPending(), isTrue);
      expect(c.selectionCount, 1);
    });

    test('distância digitada segue a direção do cursor', () {
      final c = withLine()..setTool(Tool.move);
      c.clickAt(const Vec2(0, 0));
      c.setCursor(const Vec2(0, 10));
      expect(c.runCommand('1500'), CommandResult.ok);
      expect((c.document.shapes.single as LineShape).a, near(const Vec2(0, 1500)));
    });

    test('deslocamento digitado usa Y para cima', () {
      for (final text in ['500,-200', '500;-200', '500 -200']) {
        final c = withLine()..setTool(Tool.move);
        c.clickAt(const Vec2(0, 0));
        c.runCommand(text);
        expect((c.document.shapes.single as LineShape).a, near(const Vec2(500, 200)), reason: text);
      }
    });

    test('"1,5" é número decimal, não par', () {
      final c = withLine()..setTool(Tool.move);
      c.clickAt(const Vec2(0, 0));
      c.setCursor(const Vec2(10, 0));
      c.runCommand('1,5');
      expect((c.document.shapes.single as LineShape).a, near(const Vec2(1.5, 0)));
    });

    test('a unidade do desenho vale para a distância digitada', () {
      final c = withLine();
      c.setUnit(LengthUnit.cm);
      c.setTool(Tool.move);
      c.clickAt(const Vec2(0, 0));
      c.setCursor(const Vec2(10, 0));
      c.runCommand('2');
      expect((c.document.shapes.single as LineShape).a, near(const Vec2(20, 0)));
    });

    test('rotate 45 digitado antes vale depois do ponto base', () {
      final c = withLine();
      expect(c.runCommand('rotate 90'), CommandResult.ok);
      expect(c.tool, Tool.rotate);
      expect(c.pendingTransformValue, '90');
      c.clickAt(const Vec2(0, 0));
      final l = c.document.shapes.single as LineShape;
      expect(l.b, near(const Vec2(0, -100)));
    });

    test('escala digitada e escala pelo cursor (1 m = 1x)', () {
      final c = withLine()..setTool(Tool.scale);
      c.clickAt(const Vec2(0, 0));
      c.runCommand('2');
      expect((c.document.shapes.single as LineShape).b, near(const Vec2(200, 0)));

      c.setTool(Tool.scale);
      c.clickAt(const Vec2(0, 0));
      c.clickAt(const Vec2(500, 0));
      expect((c.document.shapes.single as LineShape).b, near(const Vec2(100, 0)));
    });

    test('espelhar mantém o original por padrão; a opção desliga', () {
      final c = withLine()..setTool(Tool.mirror);
      expect(c.keepsOriginal, isTrue);
      c.clickAt(const Vec2(0, -10));
      c.clickAt(const Vec2(0, 10));
      expect(c.document.shapes, hasLength(2));
      final copy = c.document.shapes.last as LineShape;
      expect(copy.b, near(const Vec2(-100, 0)));

      c.setTool(Tool.mirror);
      c.toggleKeepOriginal();
      expect(c.keepsOriginal, isFalse);
      c.clickAt(const Vec2(0, 50));
      c.clickAt(const Vec2(100, 50));
      expect(c.document.shapes, hasLength(2));
    });

    test('girar com "manter original" cria a cópia girada', () {
      final c = withLine()..setTool(Tool.rotate);
      c.toggleKeepOriginal();
      c.clickAt(const Vec2(0, 0));
      c.runCommand('90');
      expect(c.document.shapes, hasLength(2));
      expect(c.selectedId, c.document.shapes.last.id);
    });

    test('valor inválido avisa e não muda nada', () {
      final c = withLine()..setTool(Tool.scale);
      c.clickAt(const Vec2(0, 0));
      c.runCommand('0');
      expect(c.notice, Notice.badValue);
      expect((c.document.shapes.single as LineShape).b, near(const Vec2(100, 0)));
    });

    test('todos os tipos de objeto se movem', () {
      final c = makeController();
      final shapes = <Shape>[
        line('l', const Vec2(0, 0), const Vec2(10, 0)),
        RectShape(id: 'r', layer: 0, style: style, origin: const Vec2(0, 0), width: 10, height: 5),
        CircleShape(id: 'c', layer: 0, style: style, center: const Vec2(0, 0), radius: 5),
        ArcShape(id: 'a', layer: 0, style: style, center: const Vec2(0, 0), radius: 5, start: 0, end: 1),
        PolylineShape(id: 'p', layer: 0, style: style, points: const [Vec2(0, 0), Vec2(5, 5), Vec2(9, 0)]),
        FreehandShape(id: 'f', layer: 0, style: style, points: const [Vec2(0, 0), Vec2(1, 1), Vec2(2, 0)]),
        DimensionShape(
          id: 'd',
          layer: 0,
          style: style,
          dimKind: DimKind.aligned,
          p1: const Vec2(0, 0),
          p2: const Vec2(10, 0),
          place: const Vec2(5, -5),
        ),
      ];
      c.document.shapes = shapes;
      c.selectAll();
      c.setTool(Tool.move);
      c.clickAt(const Vec2(0, 0));
      c.runCommand('100;0');
      for (final (i, s) in c.document.shapes.indexed) {
        expect(s.bounds.x, closeTo(shapes[i].bounds.x + 100, 1e-6), reason: s.runtimeType.toString());
      }
    });
  });

  group('área de transferência', () {
    test('Ctrl+C e Ctrl+V: o colado segue o cursor até o clique', () {
      final c = makeController();
      c.addShape(line('l1', const Vec2(0, 0), const Vec2(100, 0)));
      c.copySelection();
      expect(c.clipboardCount, 1);
      expect(c.notice, Notice.copied);
      c.setCursor(const Vec2(500, 500));
      c.startPaste();
      expect(c.tool, Tool.paste);
      c.setCursor(const Vec2(1000, 1000));
      expect(c.transformPreview.single.bounds.center, near(const Vec2(1000, 1000)));
      c.clickAt(const Vec2(1000, 1000));
      expect(c.document.shapes, hasLength(2));
      expect(c.tool, Tool.select);
      expect(c.selectedId, isNot('l1'));
      expect(c.document.shapes.last.bounds.center, near(const Vec2(1000, 1000)));
    });

    test('Esc cancela a colagem', () {
      final c = makeController();
      c.addShape(line('l1', const Vec2(0, 0), const Vec2(100, 0)));
      c.copySelection();
      c.startPaste();
      expect(c.cancelPending(), isTrue);
      expect(c.tool, Tool.select);
      expect(c.document.shapes, hasLength(1));
    });

    test('Ctrl+D duplica ao lado com id novo', () {
      final c = makeController();
      c.addShape(line('l1', const Vec2(0, 0), const Vec2(100, 0)));
      c.duplicateSelection();
      expect(c.document.shapes, hasLength(2));
      final dup = c.document.shapes.last;
      expect(dup.id, isNot('l1'));
      expect(c.selectedId, dup.id);
      expect(dup.bounds.x, greaterThan(0));
    });
  });

  test('comandos novos existem nas três línguas', () {
    for (final name in ['move', 'mover', 'm', 'copy', 'copiar', 'rotate', 'girar', 'mirror', 'espelhar', 'scale', 'escalar', 'paste', 'colar', 'duplicar']) {
      expect(parseCommand(name), isNotNull, reason: name);
    }
  });
}
