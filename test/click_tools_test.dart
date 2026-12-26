import 'package:flutter_test/flutter_test.dart';
import 'package:sketchcad/core/document.dart';
import 'package:sketchcad/core/geometry.dart';
import 'package:sketchcad/core/units.dart';
import 'package:sketchcad/editor/editor_controller.dart';

EditorController makeController() {
  final doc = SketchDocument(id: 'd', name: 't', unit: LengthUnit.cm);
  return EditorController(doc)
    ..scale = 0.1
    ..snapGrid = false
    ..snapEndpoint = false
    ..snapMidpoint = false
    ..snapCenter = false
    ..snapIntersection = false;
}

void main() {
  group('linha, retângulo e círculo por cliques', () {
    test('linha: cada clique cria um trecho separado a partir do último ponto', () {
      final c = makeController()..setTool(Tool.line);
      expect(c.hint, ToolHint.lineStart);
      c.clickAt(const Vec2(0, 0));
      expect(c.hint, ToolHint.lineNext);
      expect(c.document.shapes, isEmpty);
      c.setCursor(const Vec2(500, 0));
      expect((c.draft! as LineShape).b, const Vec2(500, 0));
      c.clickAt(const Vec2(1000, 0));
      c.clickAt(const Vec2(1000, 1000));

      final lines = c.document.shapes.cast<LineShape>();
      expect(lines.length, 2);
      expect(lines[0].id, isNot(lines[1].id));
      expect(lines[1].a, lines[0].b);
      expect(c.hasPending, isTrue);

      expect(c.finishLine(), isTrue);
      expect(c.hasPending, isFalse);
      expect(c.draft, isNull);
      expect(c.tool, Tool.line);
      expect(c.document.shapes.length, 2);
      expect(c.finishLine(), isFalse);
    });

    test('linha: Esc termina sem apagar os trechos', () {
      final c = makeController()..setTool(Tool.line);
      c.clickAt(const Vec2(0, 0));
      c.clickAt(const Vec2(1000, 0));
      expect(c.cancelPending(), isTrue);
      expect(c.document.shapes.length, 1);
      expect(c.hasPending, isFalse);
    });

    test('linha: clicar de novo no último ponto termina; no primeiro, não', () {
      final c = makeController()..setTool(Tool.line);
      c.clickAt(const Vec2(0, 0));
      c.clickAt(const Vec2(0, 0));
      expect(c.pendingPoints, const [Vec2(0, 0)]);
      c.clickAt(const Vec2(1000, 0));
      c.clickAt(const Vec2(1050, 0)); // toque duplo, 5 px ao lado
      expect(c.document.shapes.length, 1);
      expect(c.hasPending, isFalse);
    });

    test('linha: desfazer volta ao ponto anterior e refazer termina a sequência', () {
      final c = makeController()..setTool(Tool.line);
      c.clickAt(const Vec2(0, 0));
      c.clickAt(const Vec2(1000, 0));
      c.clickAt(const Vec2(1000, 1000));
      c.undo();
      expect(c.pendingPoints, const [Vec2(0, 0), Vec2(1000, 0)]);
      expect((c.draft! as LineShape).a, const Vec2(1000, 0));
      c.clickAt(const Vec2(2000, 0));
      expect((c.document.shapes.last as LineShape).a, const Vec2(1000, 0));
      c.undo();
      c.redo();
      expect(c.document.shapes.length, 2);
      expect(c.hasPending, isFalse);
    });

    test('linha: o ortogonal vale entre os cliques', () {
      final c = makeController()
        ..setTool(Tool.line)
        ..ortho = true;
      c.clickAt(const Vec2(0, 0));
      c.clickAt(const Vec2(1000, 200));
      expect((c.document.shapes.single as LineShape).b, const Vec2(1000, 0));
    });

    test('retângulo: dois cantos, também com o ortogonal ligado', () {
      final c = makeController()
        ..setTool(Tool.rect)
        ..ortho = true;
      expect(c.hint, ToolHint.rectFrom);
      c.clickAt(const Vec2(1000, 500));
      expect(c.hint, ToolHint.rectTo);
      c.clickAt(const Vec2(1000, 0)); // sem largura: continua esperando
      expect(c.document.shapes, isEmpty);
      c.clickAt(const Vec2(0, 0));
      final rect = c.document.shapes.single as RectShape;
      expect((rect.width, rect.height), (1000, 500));
      expect(c.selectedId, rect.id);
      expect(c.hasPending, isFalse);
      expect(c.draft, isNull);
    });

    test('círculo: centro e raio', () {
      final c = makeController()..setTool(Tool.circle);
      expect(c.hint, ToolHint.circleCenter);
      c.clickAt(const Vec2(100, 100));
      expect(c.hint, ToolHint.circleRadius);
      c.clickAt(const Vec2(100, 500));
      final circle = c.document.shapes.single as CircleShape;
      expect(circle.center, const Vec2(100, 100));
      expect(circle.radius, closeTo(400, 1e-9));
    });

    test('trocar de ferramenta descarta o primeiro clique', () {
      final c = makeController()..setTool(Tool.rect);
      c.clickAt(const Vec2(0, 0));
      c.setTool(Tool.circle);
      expect(c.hasPending, isFalse);
    });
  });

  group('arco', () {
    test('três cliques criam o arco e a ferramenta continua ativa', () {
      final c = makeController()..setTool(Tool.arc);
      expect(c.hint, ToolHint.arcStart);
      c.clickAt(const Vec2(0, 0));
      expect(c.hint, ToolHint.arcThrough);
      c.clickAt(const Vec2(500, -500));
      expect(c.hint, ToolHint.arcEnd);
      c.clickAt(const Vec2(1000, 0));

      expect(c.document.shapes.length, 1);
      final arc = c.document.shapes.first as ArcShape;
      expect(arc.radius, closeTo(500, 1e-6));
      expect(c.tool, Tool.arc);
      expect(c.hasPending, isFalse);
      expect(c.selectedIds, isEmpty);
    });

    test('pontos alinhados: aviso e nada é criado', () {
      final c = makeController()..setTool(Tool.arc);
      c.clickAt(const Vec2(0, 0));
      c.clickAt(const Vec2(500, 0));
      c.clickAt(const Vec2(1000, 0));
      expect(c.document.shapes, isEmpty);
      expect(c.notice, Notice.arcCollinear);
    });

    test('por centro, início e fim', () {
      final c = makeController()
        ..setTool(Tool.arc)
        ..setArcByCenter(true);
      expect(c.hint, ToolHint.arcCenter);
      c.clickAt(const Vec2(0, 0));
      c.clickAt(const Vec2(1000, 0));
      c.clickAt(const Vec2(0, -1000));
      final arc = c.document.shapes.single as ArcShape;
      expect(arc.center, const Vec2(0, 0));
      expect(arc.radius, closeTo(1000, 1e-6));
    });

    test('cancelar descarta os pontos clicados', () {
      final c = makeController()..setTool(Tool.arc);
      c.clickAt(const Vec2(0, 0));
      expect(c.hasPending, isTrue);
      expect(c.cancelPending(), isTrue);
      expect(c.hasPending, isFalse);
      expect(c.cancelPending(), isFalse);
    });
  });

  group('polilinha', () {
    test('cliques, backspace e concluir', () {
      final c = makeController()..setTool(Tool.polyline);
      c.clickAt(const Vec2(0, 0));
      c.clickAt(const Vec2(1000, 0));
      c.clickAt(const Vec2(1000, 1000));
      expect(c.pendingPoints.length, 3);
      c.removeLastVertex();
      expect(c.pendingPoints.length, 2);
      c.clickAt(const Vec2(1000, 1000));
      expect(c.finishPolyline(), isTrue);

      final poly = c.document.shapes.single as PolylineShape;
      expect(poly.vertexCount, 3);
      expect(poly.closed, isFalse);
      expect(c.hasPending, isFalse);
    });

    test('fechar exige três vértices', () {
      final c = makeController()..setTool(Tool.polyline);
      c.clickAt(const Vec2(0, 0));
      c.clickAt(const Vec2(1000, 0));
      expect(c.canClosePolyline, isFalse);
      expect(c.finishPolyline(closed: true), isFalse);
      expect(c.notice, Notice.polylineTooShort);
      c.clickAt(const Vec2(1000, 1000));
      expect(c.finishPolyline(closed: true), isTrue);
      expect((c.document.shapes.single as PolylineShape).closed, isTrue);
    });

    test('duplo clique no último vértice conclui', () {
      final c = makeController()..setTool(Tool.polyline);
      c.clickAt(const Vec2(0, 0));
      c.clickAt(const Vec2(1000, 0));
      c.clickAt(const Vec2(1000, 1000));
      c.clickAt(const Vec2(1000, 1000));
      expect((c.document.shapes.single as PolylineShape).vertexCount, 3);
    });

    test('arrastar o ponto médio insere um vértice, e Delete tira só o vértice', () {
      final c = makeController();
      c.addShape(const PolylineShape(
        id: 'p',
        layer: 0,
        points: [Vec2(0, 0), Vec2(1000, 0), Vec2(1000, 1000)],
      ));
      expect(c.selectedId, 'p');

      c.beginHandleDrag(3); // ponto médio do primeiro segmento
      c.dragHandle(const Vec2(500, -300));
      c.endMove();
      var poly = c.document.shapes.single as PolylineShape;
      expect(poly.vertexCount, 4);
      expect(poly.points[1], const Vec2(500, -300));

      c.undo();
      expect((c.document.shapes.single as PolylineShape).vertexCount, 3);
      c.redo();

      c.tapHandle(1);
      expect(c.selectedVertex, 1);
      c.deleteSelected();
      poly = c.document.shapes.single as PolylineShape;
      expect(poly.vertexCount, 3);
      expect(c.selectedIds, {'p'});

      // Sem vértice escolhido, Delete apaga o objeto.
      c.deleteSelected();
      expect(c.document.shapes, isEmpty);
    });
  });

  group('offset', () {
    test('escolher o objeto, o lado e criar a cópia na mesma camada', () {
      final c = makeController();
      c.addShape(const LineShape(id: 'l', layer: 1, a: Vec2(0, 0), b: Vec2(1000, 0)));
      c.clearSelection();
      c.setTool(Tool.offset);
      c.setOffsetDistance(200);
      expect(c.hint, ToolHint.offsetPick);

      c.clickAt(const Vec2(500, 10));
      expect(c.hint, ToolHint.offsetSide);
      c.clickAt(const Vec2(500, 300));

      expect(c.document.shapes.length, 2);
      final copy = c.document.shapes.last as LineShape;
      expect(copy.a, const Vec2(0, 200));
      expect(copy.layer, 1);
      expect(c.tool, Tool.offset);
      expect(c.hint, ToolHint.offsetPick);
    });

    test('para dentro maior que o objeto: aviso e nada criado', () {
      final c = makeController();
      c.addShape(const RectShape(id: 'r', layer: 0, origin: Vec2(0, 0), width: 1000, height: 500));
      c.clearSelection();
      c.setTool(Tool.offset);
      c.setOffsetDistance(300);
      c.clickAt(const Vec2(500, 0));
      c.clickAt(const Vec2(500, 250));
      expect(c.document.shapes.length, 1);
      expect(c.notice, Notice.offsetTooSmall);
    });

    test('cota não aceita offset', () {
      final c = makeController();
      c.addShape(const DimensionShape(
        id: 'd',
        layer: 0,
        dimKind: DimKind.aligned,
        p1: Vec2(0, 0),
        p2: Vec2(1000, 0),
        place: Vec2(500, -200),
      ));
      c.clearSelection();
      c.setTool(Tool.offset);
      c.clickAt(const Vec2(500, -200));
      expect(c.notice, Notice.offsetUnsupported);
    });
  });

  group('cotas', () {
    test('alinhada: três cliques', () {
      final c = makeController()..setDimKind(DimKind.aligned);
      expect(c.tool, Tool.dim);
      c.clickAt(const Vec2(0, 0));
      c.clickAt(const Vec2(3000, 4000));
      expect(c.hint, ToolHint.dimPlace);
      c.clickAt(const Vec2(-200, 2000));
      final dim = c.document.shapes.single as DimensionShape;
      expect(dim.value, closeTo(5000, 1e-6));
    });

    test('raio: escolhe o círculo e depois o lugar', () {
      final c = makeController();
      c.addShape(const CircleShape(id: 'c', layer: 0, center: Vec2(0, 0), radius: 500));
      c.clearSelection();
      c.setDimKind(DimKind.radius);
      c.clickAt(const Vec2(500, 10));
      expect(c.hint, ToolHint.dimPlaceText);
      c.clickAt(const Vec2(900, -900));
      final dim = c.document.shapes.last as DimensionShape;
      expect(dim.dimKind, DimKind.radius);
      expect(dim.value, closeTo(500, 1e-6));
      expect(dim.p1, const Vec2(0, 0));
    });

    test('raio: clicar fora de círculo e arco avisa', () {
      final c = makeController()..setDimKind(DimKind.diameter);
      c.clickAt(const Vec2(0, 0));
      expect(c.notice, Notice.dimNeedsCircle);
    });

    test('angular: duas linhas e o lugar do arco', () {
      final c = makeController();
      c.addShape(const LineShape(id: 'h', layer: 0, a: Vec2(0, 0), b: Vec2(1000, 0)));
      c.addShape(const LineShape(id: 'v', layer: 0, a: Vec2(0, 0), b: Vec2(0, -1000)));
      c.clearSelection();
      c.setDimKind(DimKind.angular);
      c.clickAt(const Vec2(600, 0));
      c.clickAt(const Vec2(0, -600));
      expect(c.hint, ToolHint.dimPlaceArc);
      c.clickAt(const Vec2(300, -300));
      final dim = c.document.shapes.last as DimensionShape;
      expect(dim.value, closeTo(90, 1e-6));
    });

    test('angular: linhas paralelas avisam', () {
      final c = makeController();
      c.addShape(const LineShape(id: 'a', layer: 0, a: Vec2(0, 0), b: Vec2(1000, 0)));
      c.addShape(const LineShape(id: 'b', layer: 0, a: Vec2(0, 500), b: Vec2(1000, 500)));
      c.clearSelection();
      c.setDimKind(DimKind.angular);
      c.clickAt(const Vec2(500, 0));
      c.clickAt(const Vec2(500, 500));
      expect(c.notice, Notice.dimParallel);
    });
  });

  group('barra de comandos', () {
    test('ferramentas, argumentos e avisos', () {
      final c = makeController();
      expect(c.runCommand('line'), CommandResult.ok);
      expect(c.tool, Tool.line);

      c.runCommand('offset 2'); // 2 cm
      expect(c.tool, Tool.offset);
      expect(c.offsetDistanceMm, 20);

      c.runCommand('arc c');
      expect(c.tool, Tool.arc);
      expect(c.arcByCenter, isTrue);
      c.runCommand('arc');
      expect(c.arcByCenter, isFalse);

      c.runCommand('dimr');
      expect(c.tool, Tool.dim);
      expect(c.dimKind, DimKind.radius);

      expect(c.runCommand('xyz'), CommandResult.unknown);
      expect(c.notice, Notice.unknownCommand);
      expect(c.noticeArg, 'xyz');
      expect(c.runCommand('   '), CommandResult.empty);
    });

    test('liga e desliga opções e muda a unidade', () {
      final c = makeController();
      expect(c.snapGrid, isFalse);
      c.runCommand('grid on');
      expect(c.snapGrid, isTrue);
      c.runCommand('grid on');
      expect(c.snapGrid, isTrue);
      c.runCommand('grid');
      expect(c.snapGrid, isFalse);

      c.runCommand('snap on');
      expect(c.snapEndpoint && c.snapMidpoint && c.snapCenter && c.snapIntersection, isTrue);
      c.runCommand('mid off');
      expect(c.snapMidpoint, isFalse);

      c.runCommand('unit mm');
      expect(c.document.unit, LengthUnit.mm);
    });

    test('desfazer e apagar pelos comandos; help chama o retorno', () {
      final c = makeController();
      var helped = false;
      c.onHelp = () => helped = true;
      c.addShape(const LineShape(id: 'l', layer: 0, a: Vec2(0, 0), b: Vec2(10, 0)));
      c.runCommand('erase');
      expect(c.document.shapes, isEmpty);
      c.runCommand('undo');
      expect(c.document.shapes.length, 1);
      c.runCommand('?');
      expect(helped, isTrue);
    });
  });
}
