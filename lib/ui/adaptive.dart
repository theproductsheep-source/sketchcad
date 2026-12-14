import 'dart:ui' show Size;

import 'package:flutter/widgets.dart';

/// Os três formatos de tela do app. Em celulares a orientação é livre.
enum FormFactor { desktop, phonePortrait, phoneLandscape }

/// Telas com o menor lado a partir de 600 px lógicos (desktop e tablets)
/// usam o layout de desktop; abaixo disso, o de celular conforme a orientação.
FormFactor formFactorOf(Size size) {
  if (size.shortestSide >= 600) return FormFactor.desktop;
  return size.width > size.height ? FormFactor.phoneLandscape : FormFactor.phonePortrait;
}

/// Tamanhos de ícones e botões que acompanham a largura da janela.
///
/// Telas de toque ganham botões maiores; janelas de desktop usam ícones
/// menores, e monitores grandes crescem um pouco.
class UiMetrics {
  const UiMetrics({required this.toolIcon, required this.toolButton, required this.barIcon});

  /// Ícone da paleta de ferramentas.
  final double toolIcon;

  /// Lado do botão da paleta de ferramentas.
  final double toolButton;

  /// Ícone dos botões das barras (topo e tela inicial).
  final double barIcon;

  factory UiMetrics.forWidth(double width) {
    if (width < 600) return const UiMetrics(toolIcon: 22, toolButton: 44, barIcon: 22);
    if (width < 1700) return const UiMetrics(toolIcon: 20, toolButton: 40, barIcon: 20);
    return const UiMetrics(toolIcon: 22, toolButton: 44, barIcon: 22);
  }

  factory UiMetrics.of(BuildContext context) => UiMetrics.forWidth(MediaQuery.sizeOf(context).width);
}
