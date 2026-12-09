import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sketchcad/app.dart';
import 'package:sketchcad/core/document.dart';
import 'package:sketchcad/core/library.dart';
import 'package:sketchcad/core/settings.dart';
import 'package:sketchcad/core/units.dart';

Future<(SettingsController, LibraryController)> setUpControllers() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final settings = SettingsController(prefs)..load();
  final library = LibraryController(prefs)..load();
  return (settings, library);
}

void main() {
  testWidgets('sem desenhos, a tela inicial convida a criar o primeiro', (tester) async {
    final (settings, library) = await setUpControllers();
    settings.setLanguage('en');
    await tester.pumpWidget(SketchCadApp(settings: settings, library: library));
    await tester.pumpAndSettle();

    expect(find.text('SketchCAD'), findsWidgets);
    expect(find.text('Start your first drawing'), findsOneWidget);
  });

  testWidgets('trocar o idioma traduz a tela inicial', (tester) async {
    final (settings, library) = await setUpControllers();
    settings.setLanguage('pt');
    await tester.pumpWidget(SketchCadApp(settings: settings, library: library));
    await tester.pumpAndSettle();
    expect(find.text('Comece seu primeiro desenho'), findsOneWidget);

    settings.setLanguage('es');
    await tester.pumpAndSettle();
    expect(find.text('Empieza tu primer dibujo'), findsOneWidget);
  });

  testWidgets('desenhos criados aparecem nos recentes', (tester) async {
    final (settings, library) = await setUpControllers();
    settings.setLanguage('en');
    library.createDocument(
      name: 'planta-sala',
      template: TemplateKind.plan,
      unit: LengthUnit.cm,
      page: PageSize.unlimited,
    );
    await tester.pumpWidget(SketchCadApp(settings: settings, library: library));
    await tester.pumpAndSettle();

    expect(find.text('planta-sala'), findsOneWidget);
    expect(find.text('Start your first drawing'), findsNothing);
  });
}
