# SketchCAD

App de prototipação e desenho técnico rápido, em Flutter, para **Windows, Linux e Android**.

> **Estado atual:** tela inicial, editor 2D (linha, retângulo, círculo, arco, polilinha,
> offset, cotas, **pincel (desenho livre) e grade de perspectiva como guia**), barra de
> comandos, snap configurável, réguas, camadas, atalhos configuráveis, três idiomas
> (pt-BR, en, es), três unidades (mm, cm, m) e tema claro/escuro.
> **Arquivos:** salvar/abrir `.skcad` (JSON legível), salvamento automático, exportar
> DXF, SVG e PNG e importar DXF básico.
> O build e os testes rodam no GitHub Actions (`.github/workflows/build.yml`).
> **macOS não faz parte das plataformas no momento.**

Documento de produto: [docs/PRD.md](docs/PRD.md).
Design da interface: [Figma](https://www.figma.com/design/vMDfm4ZkYZf558BgySUAtp/SketchCAD).
O novo design entra no app em cinco etapas, descritas no PRD.

## Requisitos

- Flutter 3.27 ou mais novo (Dart 3.5+)
- Para cada plataforma, o toolchain padrão do Flutter (`flutter doctor`):
  Visual Studio (Windows), cmake/GTK (Linux), Android Studio/SDK (Android)

## Primeiros passos

Esta pasta tem só o código do app (`lib/`, `test/`, `pubspec.yaml`). As pastas de cada
plataforma são geradas pelo Flutter:

```bash
cd sketchcad

# 1. Gera windows/, linux/ e android/ sem tocar em lib/ e test/
flutter create . --project-name sketchcad --platforms=windows,linux,android

# 1b. Aplica o ícone do app (precisa de Python com Pillow: pip install pillow)
python3 tool/apply_icons.py

# 2. Baixa as dependências e gera as traduções (lib/l10n/app_localizations*.dart)
flutter pub get
flutter gen-l10n

# 3. Confere o código e roda os testes
flutter analyze
flutter test

# 4. Roda o app
flutter run -d windows     # ou linux, ou o id do aparelho Android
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
    skcad_file.dart       formato .skcad (JSON legível) para salvar e abrir desenhos
    file_service.dart     seletor de arquivos do sistema (trocável nos testes)
    exporters.dart        exportação DXF (R12) e SVG
    import_dxf.dart       importação de DXF de texto (linha, círculo, arco, polilinhas)
    freehand.dart         simplificação e suavização do traço do pincel
    perspective.dart      grade de perspectiva (1 e 2 pontos): linhas, nós, alças e travas
    units.dart            mm / cm / m: conversão, formatação e leitura por idioma
    geometry.dart         Vec2, BBox, Shape (linha, retângulo, círculo, arco, polilinha, cota)
    offset.dart           offset (cópia paralela) de cada tipo de objeto
    commands.dart         tabela de comandos da barra de comandos e interpretação do texto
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
    command_bar.dart      barra de comandos (Enter) e dica/controles da ferramenta ativa
    editor_page.dart      3 layouts do editor + atalhos de teclado
    document_files.dart   salvar, salvar como, exportar e salvamento automático
    png_export.dart       desenho do PNG (dart:ui)
    editor_widgets.dart   barra superior, ferramentas, chips de snap, unidade, zoom
    side_panel.dart       propriedades editáveis, estilo (cor, espessura, traço) e camadas
    rulers.dart           réguas horizontal e vertical na unidade do desenho
tool/apply_icons.py       aplica o ícone em android/, windows/ e linux/ (rodar após flutter create)
assets/icon/              ícone do app (icon.svg é o original)
assets/icons/             ícones da interface (SVG, proposta provisória); enum em lib/ui/sk_icons.dart
test/                     unidades, geometria, comandos, ferramentas, editor, biblioteca e telas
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
| Excluir a seleção | lixeira na barra do topo | Delete, Backspace ou a lixeira na barra do topo |
| Editar pontos | arrastar as alças do objeto selecionado | idem; a alça redonda no meio da linha cria um vértice novo |
| Mover a vista | dois dedos, ou ferramenta Mover | ferramenta Mover (H) ou botão do meio do mouse |
| Zoom | pinça | roda do mouse |

### Barra de comandos

No editor, **Enter** abre a barra de comandos (ou o botão `>_` da barra superior). Digite um comando
e aperte Enter: `line`, `rect`, `circle`, `arc`, `polyline`, `offset 20`, `dim`, `dimr`, `grid off`,
`unit mm`... **Tab** completa, **↑/↓** repetem comandos, **Esc** fecha. Cada comando tem
abreviação e nomes em português e espanhol. A lista completa, com exemplos e atalhos, está na
página **Comandos** da tela inicial (também em `?` na barra).

### Ferramentas por cliques

- **Arco (A):** 3 pontos (início, ponto por onde passa, fim) ou, com `arc c`, centro, início e fim.
- **Polilinha (P):** cada clique é um vértice; Enter ou duplo clique conclui, **C** fecha,
  Backspace volta um vértice. Com ela selecionada, arraste os pontos médios para criar vértices e
  use Delete para apagar o vértice escolhido.
- **Offset (O):** informe a distância (`offset 20` ou o campo da barra de dicas), clique no objeto e
  no lado desejado. Vale para linha, retângulo, círculo, arco e polilinha (cantos em esquadro).
  Casos que se cruzariam sozinhos mostram um aviso na primeira versão.
- **Cotas (D):** alinhada, horizontal, vertical, raio, diâmetro e angular. Cada cota é um objeto
  próprio e, por enquanto, **não acompanha** o objeto medido se ele for movido.

Os atalhos de teclado são configuráveis: **Atalhos de teclado**, na tela inicial ou nas
configurações (no celular, as configurações do editor ficam no menu Arquivo). Cada ação aceita vários atalhos, com aviso de conflito e botão para restaurar o padrão.

## O que ainda não existe

1. **Exportar PDF** (DXF, SVG e PNG já funcionam).
2. **Modificar:** copiar e colar, mover com ponto base, girar, espelhar e escalar (lote 4).
3. **Precisão:** medida digitada ao desenhar, rastreamento polar e snaps novos (lote 5).
4. **Aparar, estender, concordância, chanfro** e blocos reutilizáveis (lote 6).
5. Ferramenta de **texto** e cotas associadas ao objeto medido.
6. **Restrições** e múltiplas folhas.
7. Ajuste fino de **desempenho** para milhares de objetos (estrutura espacial).

## Arquivos, exportação e limites

- **Desktop (Windows/Linux):** o desenho fica ligado ao arquivo `.skcad` escolhido; *Salvar*
  (Ctrl+S) regrava o mesmo arquivo e o salvamento automático também (menu Arquivo ou comando
  `autosave`). *Salvar como* é Ctrl+Shift+S; *Exportar* é Ctrl+E (ou `export png`).
- **Android:** o seletor do sistema não devolve um arquivo que o app possa regravar. Os arquivos
  são cópias: *Salvar* equivale a *Salvar como* e o salvamento automático vale só para a cópia
  guardada no app.
- **Exportação:** as cotas saem como linhas e texto, não como cotas editáveis. Objetos do pincel
  saem como polilinhas.
- **Importar DXF:** só DXF de texto (não binário); entram linha, círculo, arco e polilinhas.
  Textos, blocos, hachuras e arcos de polilinha (bulge) são ignorados, com aviso.
- **Perspectiva:** a grade é só um guia (1 e 2 pontos), com captura nos cruzamentos e trava nas
  direções de fuga; os objetos não são deformados sobre o plano.
