import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sketchcad/app.dart';
import 'package:sketchcad/core/document.dart';
import 'package:sketchcad/core/file_service.dart';
import 'package:sketchcad/core/geometry.dart';
import 'package:sketchcad/core/library.dart';
import 'package:sketchcad/core/settings.dart';
import 'package:sketchcad/core/skcad_file.dart';
import 'package:sketchcad/core/units.dart';
import 'package:sketchcad/editor/editor_page.dart';

import 'app_fonts.dart';

/// Sempre escolhe o mesmo arquivo.
class OneFile implements FileService {
  OneFile(this.file);

  final PickedFile file;

  @override
  bool get canLinkFiles => true;

  @override
  Future<PickedFile?> pickOpen() async => file;

  @override
  Future<String?> pickSave({
    required String fileName,
    required List<String> extensions,
    required Uint8List bytes,
    String? dialogTitle,
  }) async =>
      null;

  @override
  Future<void> writeFile(String path, Uint8List bytes) async {}

  @override
  Future<Uint8List?> readFile(String path) async => null;
}

const line = LineShape(id: 'l', layer: 0, a: Vec2(0, 0), b: Vec2(100, 0));

void main() {
  setUpAll(loadAppFonts);

  late LibraryController library;
  late SketchDocument inApp;

  /// Abre pela tela inicial um arquivo vazio já ligado a um desenho que, no
  /// app, tem os objetos [shapes].
  Future<void> reopen(WidgetTester tester, List<Shape> shapes) async {
    tester.view
      ..physicalSize = const Size(1400, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = SettingsController(prefs)
      ..load()
      ..setLanguage('pt')
      ..setAutosave(false);
    library = LibraryController(prefs)..load();
    final saved = SketchDocument(id: 'x', name: 'planta', unit: LengthUnit.cm);
    inApp = library.importDocument(saved, path: '/planta.skcad');
    inApp.shapes = shapes;
    library.saveDocument(inApp);
    final file = PickedFile(
      name: 'planta.skcad',
      bytes: Uint8List.fromList(utf8.encode(encodeSkcad(saved))),
      path: '/planta.skcad',
      modified: DateTime(2020, 12, 18, 16, 42),
    );
    await tester.pumpWidget(
      SketchCadApp(settings: settings, library: library, files: OneFile(file)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abrir arquivo'));
    await tester.pumpAndSettle();
  }

  List<Shape> shapesNow() => library.loadDocument(inApp.id)!.shapes;

  testWidgets('versões diferentes: pergunta e pode manter a do app', (tester) async {
    await reopen(tester, const [line]);
    expect(find.text('Qual versão abrir?'), findsOneWidget);
    expect(find.text('No arquivo: 18 dez 2020, 16:42'), findsOneWidget);
    expect(find.byType(EditorPage), findsNothing);

    await tester.tap(find.text('Usar a do app'));
    await tester.pumpAndSettle();
    expect(find.byType(EditorPage), findsOneWidget);
    expect(shapesNow(), hasLength(1));
    expect(library.count, 1);
  });

  testWidgets('versões diferentes: pode trocar pela do arquivo', (tester) async {
    await reopen(tester, const [line]);
    await tester.tap(find.text('Usar o arquivo'));
    await tester.pumpAndSettle();
    expect(find.byType(EditorPage), findsOneWidget);
    expect(shapesNow(), isEmpty);
    expect(library.count, 1);
  });

  testWidgets('fechar a pergunta não abre nem muda nada', (tester) async {
    await reopen(tester, const [line]);
    await tester.tap(find.byTooltip('Fechar'));
    await tester.pumpAndSettle();
    expect(find.byType(EditorPage), findsNothing);
    expect(shapesNow(), hasLength(1));
  });

  testWidgets('versões iguais: abre direto', (tester) async {
    await reopen(tester, const []);
    expect(find.text('Qual versão abrir?'), findsNothing);
    expect(find.byType(EditorPage), findsOneWidget);
  });
}
