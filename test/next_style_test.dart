import 'package:flutter_test/flutter_test.dart';
import 'package:sketchcad/core/document.dart';
import 'package:sketchcad/core/geometry.dart';
import 'package:sketchcad/core/units.dart';
import 'package:sketchcad/editor/editor_controller.dart';

const blue = 0xFF2F6FED;

EditorController newController() =>
    EditorController(SketchDocument(id: 't', name: 't', unit: LengthUnit.mm))
      ..snapGrid = false
      ..scale = 1;

void drag(EditorController c, Vec2 a, Vec2 b) => c
  ..startDraw(a)
  ..updateDraw(b)
  ..endDraw();

void main() {
  test('sem seleção, o estilo vale para o próximo objeto e não entra no desfazer', () {
    final c = newController()..setTool(Tool.line);
    c.setStyle(color: blue, width: 3, dash: LineDash.dashed);
    expect(c.canUndo, isFalse);
    const style = ShapeStyle(color: blue, width: 3, dash: LineDash.dashed);

    drag(c, const Vec2(0, 0), const Vec2(100, 0));
    for (final tool in [Tool.rect, Tool.circle]) {
      c.setTool(tool);
      drag(c, const Vec2(0, 0), const Vec2(80, 60));
    }
    c.setTool(Tool.polyline);
    c
      ..clickAt(const Vec2(0, 200))
      ..clickAt(const Vec2(100, 200))
      ..finishPolyline();
    c.setTool(Tool.arc);
    c
      ..clickAt(const Vec2(0, 300))
      ..clickAt(const Vec2(50, 250))
      ..clickAt(const Vec2(100, 300));
    expect(c.document.shapes, hasLength(5));
    expect(c.document.shapes.map((s) => s.style), everyElement(style));
  });

  test('voltar ao automático faz o próximo objeto seguir a camada', () {
    final c = newController()..setStyle(color: blue, width: 3);
    c.setStyle(resetColor: true, resetWidth: true);
    c.setTool(Tool.line);
    drag(c, const Vec2(0, 0), const Vec2(100, 0));
    expect(c.document.shapes.single.style.isDefault, isTrue);
  });

  test('a cota usa a cor e a espessura, mas nunca o tracejado', () {
    final c = newController()
      ..setStyle(color: blue, width: 2, dash: LineDash.dotted)
      ..setDimKind(DimKind.horizontal);
    c
      ..clickAt(const Vec2(0, 0))
      ..clickAt(const Vec2(100, 0))
      ..clickAt(const Vec2(50, 40));
    expect(c.document.shapes.single.style, const ShapeStyle(color: blue, width: 2));
  });

  test('no pincel, a espessura do estilo é a do pincel e não passa para a linha', () {
    final c = newController()..setTool(Tool.brush);
    c.setStyle(width: 6, color: blue);
    expect(c.brushWidthPx, 6);
    expect(c.nextStyle.width, isNull);
    c
      ..brushStart(const Vec2(0, 0))
      ..brushMove(const Vec2(50, 50))
      ..brushEnd();
    expect(c.document.shapes.single.style, const ShapeStyle(color: blue, width: 6));
    c.setStyle(resetWidth: true);
    expect(c.brushWidthPx, EditorController.defaultBrushWidth);
  });

  test('com a Seleção, mudar o estilo do objeto não muda o do próximo', () {
    final c = newController()..setTool(Tool.line);
    drag(c, const Vec2(0, 0), const Vec2(100, 0));
    c.setTool(Tool.select);
    c.select(c.document.shapes.single.id);
    c.setStyle(color: blue);
    expect(c.document.shapes.single.style.color, blue);
    expect(c.nextStyle.color, isNull);
    // Escolher uma ferramenta de desenho solta a seleção.
    c.setTool(Tool.rect);
    expect(c.selectionCount, 0);
  });

  test('logo depois de desenhar, o estilo muda o objeto e os próximos', () {
    final c = newController()..setTool(Tool.rect);
    drag(c, const Vec2(0, 0), const Vec2(100, 50));
    expect(c.selectionCount, 1);
    c.setStyle(color: blue);
    drag(c, const Vec2(200, 0), const Vec2(300, 50));
    expect(c.document.shapes.map((s) => s.style.color), everyElement(blue));
  });
}
