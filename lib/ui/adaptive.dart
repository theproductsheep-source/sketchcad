import 'package:flutter/material.dart';

/// Os formatos de tela do app. O tablet e o celular têm alvos de toque
/// maiores; no celular a orientação é livre.
enum FormFactor {
  desktop,
  tablet,
  phonePortrait,
  phoneLandscape;

  bool get isPhone => this == phonePortrait || this == phoneLandscape;

  /// Interface para o toque: controles com pelo menos 44 px.
  bool get touch => this != desktop;
}

/// Largura a partir da qual os dois painéis fixos do computador cabem ao lado
/// do desenho. Janelas menores usam a interface do tablet.
const desktopMinWidth = 1100.0;

/// Escolhe a interface pelo tamanho da tela e pelo sistema: menor lado abaixo
/// de 600 px lógicos é celular; Android é tablet; Windows e Linux são
/// computador, a não ser em janelas estreitas.
FormFactor formFactorOf(Size size, TargetPlatform platform) {
  if (size.shortestSide < 600) {
    final desktop = _isDesktop(platform);
    // Uma janela baixa e larga no computador continua sendo computador.
    if (desktop && size.width >= desktopMinWidth) return FormFactor.desktop;
    return size.width > size.height ? FormFactor.phoneLandscape : FormFactor.phonePortrait;
  }
  return _isDesktop(platform) && size.width >= desktopMinWidth
      ? FormFactor.desktop
      : FormFactor.tablet;
}

bool _isDesktop(TargetPlatform platform) => switch (platform) {
      TargetPlatform.windows || TargetPlatform.linux || TargetPlatform.macOS => true,
      _ => false,
    };

/// Formato da tela atual. O teclado virtual não conta: ele muda os
/// `viewInsets`, não o tamanho.
FormFactor formFactor(BuildContext context) =>
    formFactorOf(MediaQuery.sizeOf(context), Theme.of(context).platform);

/// Medidas dos controles, que crescem nas telas de toque.
class UiMetrics {
  const UiMetrics._({
    required this.control,
    required this.button,
    required this.toolButton,
    required this.menuItem,
  });

  /// Altura de campos, seletores e botões de texto.
  final double control;

  /// Lado dos botões de ícone das barras.
  final double button;

  /// Lado dos botões de ferramenta.
  final double toolButton;

  /// Altura das linhas de menu.
  final double menuItem;

  static const _desktop = UiMetrics._(control: 28, button: 36, toolButton: 36, menuItem: 28);
  static const _touch = UiMetrics._(control: 44, button: 48, toolButton: 48, menuItem: 44);

  factory UiMetrics.forFormat(FormFactor format) => format.touch ? _touch : _desktop;

  factory UiMetrics.of(BuildContext context) => UiMetrics.forFormat(formFactor(context));
}
