import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sketchcad/core/geometry.dart';
import 'package:sketchcad/core/document.dart';
import 'package:sketchcad/core/units.dart';
import 'package:sketchcad/editor/editor_controller.dart';
import 'package:sketchcad/editor/tool_actions.dart';
import 'package:sketchcad/l10n/app_localizations_en.dart';
import 'package:sketchcad/l10n/app_localizations_pt.dart';
import 'package:sketchcad/ui/labels.dart';

EditorController build(List<Shape> shapes) =>
    EditorController(SketchDocument(id: 'd', name: 't', unit: LengthUnit.mm, shapes: shapes));

PolylineShape polyline() => const PolylineShape(
      id: 'p',
      layer: 0,
      points: [Vec2(0, 0), Vec2(100, 0), Vec2(100, 300)],
    );

CircleShape circle() => const CircleShape(id: 'c', layer: 1, center: Vec2(0, 0), radius: 50);

void main() {
  group('vértices da polilinha', () {
    test('sem vértice selecionado, insere no meio do trecho mais longo', () {
      final c = build([polyline()])..select('p');
      c.insertVertex();
      expect((c.selected! as PolylineShape).points,
          const [Vec2(0, 0), Vec2(100, 0), Vec2(100, 150), Vec2(100, 300)]);
      expect(c.selectedVertex, 2);
      c.undo();
      expect((c.document.shapes.single as PolylineShape).vertexCount, 3);
    });

    test('remove o vértice inserido, mas nunca a polilinha', () {
      final c = build([polyline()])..select('p');
      expect(c.canRemoveVertex, isFalse);
      c.removeVertex();
      expect(c.document.shapes, hasLength(1));
      c.insertVertex();
      expect(c.canRemoveVertex, isTrue);
      c.removeVertex();
      expect((c.document.shapes.single as PolylineShape).points, polyline().points);
    });
  });

  group('camada da seleção', () {
    test('sem seleção, troca a camada ativa', () {
      final c = build([circle()])..setCurrentLayer(1);
      expect(c.activeLayer, 1);
      expect(c.canUndo, isFalse);
    });

    test('com seleção, muda a camada dos objetos num único passo', () {
      final c = build([circle(), polyline()])..selectAll();
      expect(c.currentLayer, isNull);
      c.setCurrentLayer(2);
      expect(c.document.shapes.map((s) => s.layer), [2, 2]);
      expect(c.currentLayer, 2);
      c.undo();
      expect(c.document.shapes.map((s) => s.layer), [1, 0]);
    });
  });

  test('offset já parte do objeto selecionado', () {
    final c = build([circle()])..select('c');
    c.startOffset();
    expect(c.tool, Tool.offset);
    expect(c.pickedShape?.id, 'c');
  });

  test('grade e painéis visíveis ficam nas preferências', () {
    final saved = (build([])
          ..toggleShowGrid()
          ..toggleLeftPanel()
          ..toggleRightPanel())
        .prefsToJson();
    final again = build([])..applyPrefs(saved);
    expect(again.showGrid, isFalse);
    expect(again.showLeftPanel, isFalse);
    expect(again.showRightPanel, isFalse);
  });

  test('a aba do objeto abre com a seleção e volta à anterior sem ela', () {
    final c = build([circle()]);
    final tabs = EditorTabs(c)..open(EditorTab.view);
    c.select('c');
    expect(tabs.tab, EditorTab.object);
    c.clearSelection();
    expect(tabs.tab, EditorTab.view);
    tabs.dispose();
  });

  test('datas dos desenhos: hoje, ontem e por extenso', () async {
    await initializeDateFormatting();
    final now = DateTime(2026, 12, 24, 16);
    String label(DateTime when) => modifiedLabel(AppLocalizationsPt(), when, 'pt', now: now);
    expect(label(DateTime(2026, 12, 24, 9, 5)), 'Hoje, 09:05');
    expect(label(DateTime(2026, 12, 23, 23, 59)), 'Ontem, 23:59');
    expect(label(DateTime(2026, 12, 11, 18, 30)), '11 dez, 18:30');
    expect(modifiedLabel(AppLocalizationsEn(), DateTime(2026, 12, 11, 18, 30), 'en', now: now),
        'Dec 11, 18:30');
  });
}
