# SketchCAD

App de prototipação e desenho técnico rápido, em Flutter, para **Windows, macOS, Linux e Android**.

> **Estado atual (v0.1):** estrutura do projeto, tela inicial, editor 2D básico, três idiomas
> (pt-BR, en, es), três unidades (mm, cm, m) e tema claro/escuro.
> **Este código foi escrito sem acesso ao Flutter SDK, então ainda não foi compilado nem
> testado.** Os primeiros passos abaixo incluem rodar `flutter analyze` e `flutter test`;
> é esperado precisar de pequenos ajustes na primeira execução.

## Requisitos

- Flutter 3.27 ou mais novo (Dart 3.5+)
- Para cada plataforma, o toolchain padrão do Flutter (`flutter doctor`):
  Visual Studio (Windows), Xcode (macOS), cmake/GTK (Linux), Android Studio/SDK (Android)

## Primeiros passos

Esta pasta tem só o código do app (`lib/`, `test/`, `pubspec.yaml`). As pastas de cada
plataforma são geradas pelo Flutter:

```bash
cd sketchcad

# 1. Gera windows/, macos/, linux/ e android/ sem tocar em lib/ e test/
flutter create . --project-name sketchcad --platforms=windows,macos,linux,android

# 2. Baixa as dependências e gera as traduções (lib/l10n/app_localizations*.dart)
flutter pub get
flutter gen-l10n

# 3. Confere o código e roda os testes
flutter analyze
flutter test

# 4. Roda o app
flutter run -d windows     # ou macos, linux, ou o id do aparelho Android
```

Observações:

- Se `flutter gen-l10n` reclamar da opção `synthetic-package` em `l10n.yaml`, apague essa linha.
- No Android, não defina `android:screenOrientation` no `AndroidManifest.xml`: a orientação
  é livre (vertical ou horizontal), como combinado.

## Estrutura

```
lib/
  main.dart               ponto de entrada
  app.dart                MaterialApp, idioma, tema, AppScope (acesso aos controladores)
  core/                   regras do app, sem widgets (fácil de testar)
    units.dart            mm / cm / m: conversão, formatação e leitura por idioma
    geometry.dart         Vec2, BBox, Shape (linha, retângulo, círculo)
    document.dart         SketchDocument, modelos, área de trabalho (A4, A3, ilimitada)
    library.dart          lista de recentes e conteúdo dos desenhos
    settings.dart         idioma, tema, unidade padrão e opções do editor (salvos no aparelho)
    shortcuts.dart        atalhos de teclado configuráveis
    theme.dart            tema claro/escuro e cores do desenho (CadColors)
  l10n/                   app_pt.arb (modelo), app_en.arb, app_es.arb
  ui/                     tela inicial e partes compartilhadas
    home_page.dart        3 layouts: desktop, celular vertical, celular horizontal
    dialogs.dart          novo desenho, configurações, ajuda, ações de um item
    adaptive.dart         escolhe o layout pelo tamanho/orientação da tela
  editor/                 editor de desenho
    editor_controller.dart  ferramentas, seleção, vista, snap, desfazer/refazer
    cad_canvas.dart       gestos (um dedo desenha, dois dedos navegam, roda dá zoom)
    cad_painter.dart      grade, folha, objetos, seleção, pré-visualização
    editor_page.dart      3 layouts do editor + atalhos de teclado
    editor_widgets.dart   barra superior, ferramentas, chips de snap, unidade, zoom
    side_panel.dart       propriedades editáveis, estilo (cor, espessura, traço) e camadas
    rulers.dart           réguas horizontal e vertical na unidade do desenho
test/                     unidades, geometria, editor, biblioteca e telas
```

## Decisões de projeto

- **Tudo é guardado em milímetros.** A unidade (mm, cm, m) só muda como os valores são mostrados e
  digitados, então trocar de unidade nunca altera o desenho nem acumula erro de arredondamento.
  A unidade é uma propriedade de cada arquivo; a unidade padrão dos novos desenhos fica nas
  configurações.
- **Orientação livre no celular.** Telas com menor lado abaixo de 600 px usam o layout de celular
  (vertical ou horizontal conforme a orientação); a partir de 600 px, o layout de desktop.
- **Núcleo separado da interface.** Tudo em `lib/core/` e `editor_controller.dart` não depende de
  widgets. Se um dia for necessário um núcleo geométrico mais pesado (por exemplo em Rust),
  ele entra por trás dessas mesmas interfaces.
- **Traduções em `.arb`.** Para um quarto idioma, crie `app_xx.arb` com as mesmas chaves e
  adicione o código em `supportedLanguages` (`lib/core/settings.dart`).

## Gestos e atalhos

| Ação | Celular / tablet | Desktop |
| --- | --- | --- |
| Desenhar | um dedo ou caneta | arrastar com o mouse |
| Selecionar | toque | clique; Shift/Ctrl + clique soma ou tira |
| Seleção por caixa | arrastar numa área vazia | idem: da esquerda para a direita pega o que está inteiro dentro; da direita para a esquerda pega também o que toca |
| Editar pontos | arrastar as alças do objeto selecionado | idem; a alça redonda no meio da linha cria um vértice novo |
| Mover a vista | dois dedos, ou ferramenta Mover | ferramenta Mover (H) ou botão do meio do mouse |
| Zoom | pinça | roda do mouse |

Os atalhos de teclado são configuráveis: **Atalhos de teclado**, na tela inicial ou nas
configurações. Cada ação aceita vários atalhos, com aviso de conflito e botão para restaurar o padrão.

## O que ainda não existe

1. **Abrir arquivo do dispositivo** e importar/exportar **DXF, SVG, PDF** (o botão mostra um aviso).
2. **Salvar em arquivos `.skcad` no disco.** Hoje os desenhos ficam em `shared_preferences`
   (`library.dart`), o que serve para testar, mas não para desenhos grandes.
3. Ferramentas de **arco, polilinha, cota e texto**.
4. **Restrições**, blocos reutilizáveis, múltiplas folhas.
5. Ajuste fino de **desempenho** para milhares de objetos (estrutura espacial).
6. Layout do **tablet** na vertical (hoje usa o layout de desktop).
