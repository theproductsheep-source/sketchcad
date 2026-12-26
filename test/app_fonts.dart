import 'dart:io';

import 'package:flutter/services.dart';

/// Carrega a Inter: sem ela, o texto dos testes sai bem mais largo que no app
/// e acusa falta de espaço onde não há.
Future<void> loadAppFonts() async {
  final loader = FontLoader('Inter');
  for (final weight in ['Regular', 'Medium', 'SemiBold']) {
    final bytes = File('assets/fonts/Inter-$weight.ttf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
}
