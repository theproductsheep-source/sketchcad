import 'dart:convert';

import 'document.dart';

/// Erro ao ler um arquivo `.skcad`.
class SkcadException implements Exception {
  const SkcadException(this.message);

  final String message;

  @override
  String toString() => 'SkcadException: $message';
}

/// Extensão do arquivo nativo do SketchCAD.
const skcadExtension = 'skcad';

/// Gera o texto de um arquivo `.skcad`: JSON legível, com cada camada e cada
/// objeto na própria linha (fácil de abrir num editor de texto e de comparar).
String encodeSkcad(SketchDocument doc) {
  final map = <String, dynamic>{'format': 'skcad', ...doc.toJson()};
  final out = StringBuffer('{\n');
  final entries = map.entries.toList();
  for (var i = 0; i < entries.length; i++) {
    final e = entries[i];
    out.write('  ${jsonEncode(e.key)}: ');
    final value = e.value;
    if (value is List && value.isNotEmpty && value.first is Map) {
      out.write('[\n');
      for (var j = 0; j < value.length; j++) {
        out.write('    ${jsonEncode(value[j])}');
        out.write(j == value.length - 1 ? '\n' : ',\n');
      }
      out.write('  ]');
    } else {
      out.write(jsonEncode(value));
    }
    out.write(i == entries.length - 1 ? '\n' : ',\n');
  }
  out.write('}\n');
  return out.toString();
}

/// Lê o texto de um arquivo `.skcad`. Lança [SkcadException] se o conteúdo
/// não for um desenho do SketchCAD.
SketchDocument decodeSkcad(String text, {String? fallbackName}) {
  final Object? raw;
  try {
    raw = jsonDecode(text.startsWith('﻿') ? text.substring(1) : text);
  } on FormatException {
    throw const SkcadException('O arquivo não é um JSON válido.');
  }
  if (raw is! Map) throw const SkcadException('O arquivo não é um desenho do SketchCAD.');
  final json = raw.cast<String, dynamic>();
  final format = json['format'];
  if (format != null && format != 'skcad') {
    throw const SkcadException('O arquivo não é um desenho do SketchCAD.');
  }
  if (!json.containsKey('shapes')) {
    throw const SkcadException('O arquivo não é um desenho do SketchCAD.');
  }
  try {
    return SketchDocument.fromJson({
      ...json,
      'id': json['id'] as String? ?? 'imported',
      'name': json['name'] as String? ?? fallbackName ?? 'sem-titulo',
    });
  } on Object catch (e) {
    throw SkcadException('Desenho inválido: $e');
  }
}
