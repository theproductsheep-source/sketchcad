import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sketchcad/core/document.dart';
import 'package:sketchcad/core/library.dart';
import 'package:sketchcad/core/units.dart';

Future<LibraryController> makeLibrary([Map<String, Object> initial = const {}]) async {
  SharedPreferences.setMockInitialValues(initial);
  final prefs = await SharedPreferences.getInstance();
  return LibraryController(prefs)..load();
}

void main() {
  test('criar, listar e recarregar desenhos', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final lib = LibraryController(prefs)..load();
    expect(lib.items, isEmpty);

    final doc = lib.createDocument(
      name: 'planta-sala',
      template: TemplateKind.plan,
      unit: LengthUnit.cm,
      page: PageSize.unlimited,
    );
    expect(lib.items.single.name, 'planta-sala');
    expect(doc.shapes, isNotEmpty);

    // Uma nova instância lê o mesmo armazenamento.
    final reloaded = LibraryController(prefs)..load();
    expect(reloaded.items.single.id, doc.id);
    expect(reloaded.loadDocument(doc.id)!.shapes.length, doc.shapes.length);
  });

  test('renomear, duplicar, fixar e excluir', () async {
    final lib = await makeLibrary();
    final a = lib.createDocument(
      name: 'a',
      template: TemplateKind.blank,
      unit: LengthUnit.mm,
      page: PageSize.a4,
    );
    final b = lib.createDocument(
      name: 'b',
      template: TemplateKind.part,
      unit: LengthUnit.mm,
      page: PageSize.a4,
    );

    lib.rename(a.id, 'peça-1');
    expect(lib.itemById(a.id)!.name, 'peça-1');
    expect(lib.loadDocument(a.id)!.name, 'peça-1');

    final copy = lib.duplicate(b.id, 'b-copia')!;
    expect(copy.id, isNot(b.id));
    expect(copy.shapes.length, b.shapes.length);
    expect(lib.count, 3);

    lib.togglePin(a.id);
    expect(lib.items.first.id, a.id); // fixados primeiro

    lib.delete(a.id);
    expect(lib.itemById(a.id), isNull);
    expect(lib.loadDocument(a.id), isNull);
    expect(lib.count, 2);
  });

  test('nome vazio não renomeia', () async {
    final lib = await makeLibrary();
    final doc = lib.createDocument(
      name: 'x',
      template: TemplateKind.blank,
      unit: LengthUnit.cm,
      page: PageSize.unlimited,
    );
    lib.rename(doc.id, '   ');
    expect(lib.itemById(doc.id)!.name, 'x');
  });
}
