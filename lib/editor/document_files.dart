import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../core/exporters.dart';
import '../core/geometry.dart' show DimensionShape, Segment;
import '../core/file_service.dart';
import '../core/library.dart';
import '../core/settings.dart';
import '../core/skcad_file.dart';
import 'editor_controller.dart';
import 'png_export.dart';

/// O que aconteceu numa operação de arquivo (a tela transforma em mensagem).
enum FileEvent { saved, saveFailed, exported, exportFailed, pngTooLarge }

typedef FileEventHandler = void Function(FileEvent event, [String? detail]);

/// Salvar, salvar como e exportar o desenho aberto, mais o salvamento
/// automático no arquivo ligado ao desenho (desktop).
///
/// O desenho sempre fica guardado no app (biblioteca); o arquivo `.skcad` é
/// uma cópia que o usuário escolhe. No Android o arquivo não fica ligado ao
/// desenho (o seletor do sistema não devolve um caminho regravável), então
/// "Salvar" funciona como "Salvar como".
class DocumentFiles extends ChangeNotifier {
  DocumentFiles({
    required this.controller,
    required this.library,
    required this.settings,
    required this.files,
    required this.onEvent,
    required this.layerName,
    required this.dimText,
    this.autosaveDelay = const Duration(seconds: 2),
  }) {
    _path = library.itemById(controller.document.id)?.path;
  }

  final EditorController controller;
  final LibraryController library;
  final SettingsController settings;
  final FileService files;
  final FileEventHandler onEvent;
  final String Function(int index) layerName;
  final String Function(DimensionShape dim) dimText;
  final Duration autosaveDelay;

  String? _path;
  bool _unsaved = false;
  Timer? _timer;
  Future<void>? _writing;
  bool _disposed = false;

  /// Conta as mudanças do desenho, para saber se houve alguma durante uma gravação.
  int _revision = 0;

  /// Caminho do arquivo ligado ao desenho, ou nulo.
  String? get path => _path;

  /// Nome do arquivo ligado (sem pasta), ou nulo.
  String? get fileName {
    final p = _path;
    if (p == null) return null;
    final i = p.lastIndexOf(RegExp(r'[\\/]'));
    return i < 0 ? p : p.substring(i + 1);
  }

  /// Há mudanças que ainda não foram para o arquivo ligado.
  bool get unsavedToFile => _path != null && _unsaved;

  /// Chamado a cada mudança do desenho.
  void documentChanged() {
    if (_path == null) return;
    _unsaved = true;
    _revision++;
    notifyListeners();
    _scheduleAutosave();
  }

  void _scheduleAutosave() {
    _timer?.cancel();
    if (_disposed || !unsavedToFile) return;
    if (settings.autosave && files.canLinkFiles) {
      _timer = Timer(autosaveDelay, () => _writeLinked(silent: true));
    }
  }

  Uint8List _bytes() => Uint8List.fromList(utf8.encode(encodeSkcad(controller.document)));

  /// Grava no arquivo ligado, depois da gravação que estiver em andamento.
  Future<void> _writeLinked({required bool silent}) async {
    while (_writing != null) {
      await _writing;
    }
    final path = _path;
    if (path == null || _disposed) return;
    final revision = _revision;
    try {
      final writing = files.writeFile(path, _bytes());
      _writing = writing.catchError((Object _) {});
      await writing;
      if (_disposed) return;
      _unsaved = _revision != revision;
      notifyListeners();
      if (!silent) onEvent(FileEvent.saved, fileName);
    } on Object catch (e) {
      if (!_disposed) onEvent(FileEvent.saveFailed, '$e');
    } finally {
      _writing = null;
    }
  }

  /// Ctrl+S.
  Future<void> save() async {
    _timer?.cancel();
    if (_path != null && files.canLinkFiles) {
      await _writeLinked(silent: false);
    } else {
      await saveAs();
    }
  }

  /// Ctrl+Shift+S.
  Future<void> saveAs() async {
    _timer?.cancel();
    final doc = controller.document;
    final revision = _revision;
    try {
      final chosen = await files.pickSave(
        fileName: '${_safeName(doc.name)}.$skcadExtension',
        extensions: const [skcadExtension],
        bytes: _bytes(),
      );
      if (chosen == null) return;
      if (files.canLinkFiles) {
        _path = chosen;
        library.linkFile(doc.id, chosen);
      }
      if (_disposed) return;
      _unsaved = _revision != revision;
      notifyListeners();
      onEvent(FileEvent.saved, chosen.split(RegExp(r'[\\/]')).last);
    } on Object catch (e) {
      if (!_disposed) onEvent(FileEvent.saveFailed, '$e');
    } finally {
      // Se a pessoa cancelou, o arquivo de antes ainda espera as mudanças.
      _scheduleAutosave();
    }
  }

  /// Gera o arquivo de exportação e pede onde salvar.
  Future<void> export(ExportOptions options) async {
    final doc = controller.document;
    final ctx = ExportContext(
      doc: doc,
      options: options,
      layerName: layerName,
      dimText: dimText,
      selection: controller.selectedIds,
    );
    final grid = controller.document.perspective;
    final guides = options.includePerspective && grid != null
        ? [for (final line in grid.lines()) line.segment]
        : const <Segment>[];
    try {
      final Uint8List bytes;
      switch (options.format) {
        case ExportFormat.dxf:
          bytes = Uint8List.fromList(utf8.encode(buildDxf(ctx, extraGuides: guides)));
        case ExportFormat.svg:
          bytes = Uint8List.fromList(utf8.encode(buildSvg(ctx, extraGuides: guides)));
        case ExportFormat.png:
          bytes = await renderPng(ctx, extraGuides: guides);
      }
      final chosen = await files.pickSave(
        fileName: '${_safeName(doc.name)}.${options.format.extension}',
        extensions: [options.format.extension],
        bytes: bytes,
      );
      if (chosen == null) return;
      onEvent(FileEvent.exported, chosen.split(RegExp(r'[\\/]')).last);
    } on PngTooLargeException catch (e) {
      onEvent(FileEvent.pngTooLarge, '${e.width}x${e.height}');
    } on Object catch (e) {
      onEvent(FileEvent.exportFailed, '$e');
    }
  }

  static String _safeName(String name) {
    final s = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    return s.isEmpty ? 'desenho' : s;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _disposed = true;
    if (_unsaved && _path != null && settings.autosave && files.canLinkFiles) {
      // Última gravação ao sair do editor; erros aqui não têm onde aparecer.
      final path = _path!;
      final bytes = _bytes();
      final writing = _writing;
      final last = writing == null
          ? files.writeFile(path, bytes)
          : writing.then((_) => files.writeFile(path, bytes));
      unawaited(last.catchError((Object _) {}));
    }
    super.dispose();
  }
}
