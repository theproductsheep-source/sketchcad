import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// Um arquivo escolhido pelo usuário.
class PickedFile {
  const PickedFile({required this.name, required this.bytes, this.path, this.modified});

  final String name;
  final Uint8List bytes;

  /// Caminho no disco, quando o sistema o informa (desktop).
  final String? path;

  /// Última alteração do arquivo, quando o sistema informa o caminho.
  final DateTime? modified;

  /// Extensão em minúsculas, sem o ponto ("skcad", "dxf").
  String get extension {
    final dot = name.lastIndexOf('.');
    return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  }
}

/// Acesso a arquivos do dispositivo. A interface existe para que os testes
/// troquem o seletor do sistema por um falso.
abstract class FileService {
  /// Verdadeiro quando o app pode regravar o mesmo arquivo depois (desktop).
  /// No Android os arquivos são cópias: o desenho continua guardado no app.
  bool get canLinkFiles;

  /// Pede ao usuário um arquivo `.skcad` ou `.dxf`. Nulo se cancelar.
  Future<PickedFile?> pickOpen();

  /// Pede onde salvar e grava [bytes]. Devolve o caminho (ou o nome, se o
  /// sistema não informar o caminho); nulo se o usuário cancelar.
  Future<String?> pickSave({
    required String fileName,
    required List<String> extensions,
    required Uint8List bytes,
    String? dialogTitle,
  });

  /// Regrava um arquivo já conhecido (salvamento automático).
  Future<void> writeFile(String path, Uint8List bytes);

  /// Lê um arquivo já conhecido, ou nulo se ele sumiu.
  Future<Uint8List?> readFile(String path);
}

/// Implementação com o seletor de arquivos do sistema.
class SystemFileService implements FileService {
  const SystemFileService();

  @override
  bool get canLinkFiles => Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  @override
  Future<PickedFile?> pickOpen() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['skcad', 'dxf'],
      withData: true,
    );
    final file = result?.files.firstOrNull;
    if (file == null) return null;
    var bytes = file.bytes;
    final path = file.path;
    if (bytes == null && path != null) bytes = await File(path).readAsBytes();
    if (bytes == null) return null;
    if (!canLinkFiles || path == null) return PickedFile(name: file.name, bytes: bytes);
    return PickedFile(
      name: file.name,
      bytes: bytes,
      path: path,
      modified: await File(path).lastModified(),
    );
  }

  @override
  Future<String?> pickSave({
    required String fileName,
    required List<String> extensions,
    required Uint8List bytes,
    String? dialogTitle,
  }) async {
    final chosen = await FilePicker.platform.saveFile(
      dialogTitle: dialogTitle,
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: extensions,
      bytes: bytes,
    );
    if (chosen == null) return null;
    if (!canLinkFiles) return chosen; // Android: o próprio seletor grava os bytes.
    // No desktop, garante a extensão e que os bytes estão no disco.
    var path = chosen;
    final lower = path.toLowerCase();
    if (!extensions.any((e) => lower.endsWith('.$e'))) path = '$path.${extensions.first}';
    await File(path).writeAsBytes(bytes, flush: true);
    return path;
  }

  @override
  Future<void> writeFile(String path, Uint8List bytes) async {
    await File(path).writeAsBytes(bytes, flush: true);
  }

  @override
  Future<Uint8List?> readFile(String path) async {
    final file = File(path);
    if (!await file.exists()) return null;
    return file.readAsBytes();
  }
}
