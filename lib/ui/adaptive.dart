import 'dart:ui' show Size;

/// Os três formatos de tela do app. Em celulares a orientação é livre.
enum FormFactor { desktop, phonePortrait, phoneLandscape }

/// Telas com o menor lado a partir de 600 px lógicos (desktop e tablets)
/// usam o layout de desktop; abaixo disso, o de celular conforme a orientação.
FormFactor formFactorOf(Size size) {
  if (size.shortestSide >= 600) return FormFactor.desktop;
  return size.width > size.height ? FormFactor.phoneLandscape : FormFactor.phonePortrait;
}
