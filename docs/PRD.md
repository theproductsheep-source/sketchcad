# PRD - SketchCAD

Versão de 2026-12-24. Cópia do documento de produto mantido no Claude Docs.

## Visão e problema

O SketchCAD é um app de CAD 2D minimalista, para Windows, Linux e Android, feito para esboçar e prototipar medidas com rapidez.

CADs completos têm centenas de comandos e interfaces pesadas. Quem só precisa rascunhar uma planta, uma peça ou um croqui cotado gasta mais tempo na ferramenta do que no desenho. O SketchCAD ocupa esse espaço: poucas ferramentas, teclado e linha de comando em primeiro lugar, e um resultado limpo com medidas confiáveis.

Três ideias guiam o produto: abrir e já desenhar, tudo ao alcance de um atalho ou comando, e nunca mais complexo do que o necessário para um protótipo.

## Público e casos de uso

O público principal é quem precisa de medidas e formas rapidamente, sem ser desenhista CAD profissional.

| Perfil | Situação típica | O que precisa |
| --- | --- | --- |
| Projetista, arquiteto ou engenheiro | Croqui de uma planta ou detalhe antes do CAD final | Medidas exatas, snap, cotas, camadas |
| Marceneiro, serralheiro, maker | Peça ou gabarito para produção | Unidades em mm, offset, círculos e arcos precisos |
| Estudante | Exercício de desenho técnico | Ferramentas básicas, interface simples, idioma local |
| Quem está em campo | Rascunho no celular ou tablet Android | Toque, tela pequena, abrir e salvar rápido |

Os casos de uso mais frequentes são: desenhar uma planta simples e cotá-la, criar o contorno de uma peça e gerar uma cópia paralela (offset), e revisar um desenho existente alterando propriedades de cada objeto.

## Plataformas e idiomas

A v1 roda em Windows, Linux e Android, a partir de um único código em Flutter. O macOS foi retirado do escopo por enquanto e pode voltar mais adiante.

| Item | Decisão |
| --- | --- |
| Plataformas | Windows, Linux, Android |
| Idiomas da interface | Português (Brasil), inglês, espanhol |
| Unidades | mm, cm, m (armazenado sempre em mm) |
| Temas | Claro e escuro |
| Entrada | Mouse e teclado (desktop), toque (Android) |
| Distribuição | Builds gerados pelo GitHub Actions a cada envio |

## Princípios de produto

Cada decisão de funcionalidade passa por cinco princípios; quando um recurso os contraria, ele fica de fora.

1. **Minimalismo:** poucas ferramentas, bem feitas. Um recurso novo só entra se resolver um caso de uso comum.
2. **Teclado e comandos primeiro:** toda ação tem atalho configurável e um comando na barra (Enter). O mouse continua funcionando, mas nunca é obrigatório.
3. **Precisão confiável:** snap, entrada numérica e unidades consistentes. O desenho guarda tudo em mm e converte só na exibição.
4. **Prévia antes de aplicar:** mudanças visuais do próprio produto são mostradas e aprovadas antes de entrarem no projeto.
5. **Igual em todo lugar:** o mesmo desenho, os mesmos comandos e os mesmos idiomas em desktop e celular.

## Escopo da v1 (o que já existe)

A v1 já está construída e passa na análise e nos testes automáticos (158 testes); falta testá-la em uso real por pessoas além do autor.

| Área | O que a v1 entrega |
| --- | --- |
| Desenho | Linha, retângulo, círculo, arco (3 pontos ou centro), polilinha (aberta ou fechada), pincel e grade de perspectiva como guia |
| Edição | Offset, seleção múltipla por janela, alças de edição, vértices de polilinha (inserir e apagar), propriedades editáveis, excluir por atalho ou pelo botão de lixeira na barra do topo |
| Medidas | Cotas alinhada, horizontal, vertical, raio, diâmetro e angular |
| Precisão | Snap por tipo (grade, extremidades, médios, centros, interseções, ortogonal), réguas, unidades mm, cm e m |
| Organização | Camadas (adicionar, remover), cor, espessura e traço por objeto |
| Arquivos | Salvar e abrir `.skcad`, salvamento automático, exportar DXF, SVG e PNG, importar DXF básico |
| Comandos | Barra de comandos (Enter) com sugestões, histórico e argumentos; página Comandos pesquisável; atalhos configuráveis |
| Interface | Tela inicial, editor, temas claro e escuro, 3 idiomas, ícone do app e conjunto de ícones próprios (SVG), layouts de computador, tablet e celular |

Limites conhecidos da v1: as cotas não acompanham o objeto quando ele é movido, não são alvo de snap nem de offset, e os casos de offset que se cruzariam sozinhos mostram um aviso em vez de desenhar.

## Interface: novo design

O novo design foi aprovado em 2026-12-24 e está no [Figma](https://www.figma.com/design/vMDfm4ZkYZf558BgySUAtp/SketchCAD). Ele junta ferramentas no estilo do AutoCAD, a organização do Revit e o visual do Figma.

- **Faixa com abas:** Desenhar, Modificar, Anotar e Exibir, mais uma aba do objeto selecionado. Camada e Estilo ficam sempre à direita; sem seleção, o Estilo vale para o próximo objeto. As opções da ferramenta ativa aparecem na faixa, logo depois dos botões; no celular, num cartão sobre o desenho. No tablet e em janelas estreitas, o Estilo vira um botão com menu, e o que não cabe vai para o botão Mais.
- **Painéis:** Camadas e Desenhos à esquerda, Propriedades à direita, linha de comando e barra de status embaixo.
- **Toque:** o tablet vem primeiro, em paisagem e em retrato, com alvos de pelo menos 44 px. O celular tem telas próprias.
- **Lixeira:** fica ao lado de Desfazer e Refazer em todas as telas, apagada quando nada está selecionado. No tablet e no celular, Configurações fica no menu Arquivo.
- **Ferramentas futuras:** os botões dos lotes 4, 5 e 6 ficam escondidos até cada ferramenta funcionar.

O design entrou no app em cinco etapas, todas prontas. O motor de desenho e os arquivos `.skcad` não mudam.

| Etapa | O que muda | Onde |
| --- | --- | --- |
| 1. Base visual | Fonte Inter, tamanhos de texto, botões, campos, menus e ícones novos | Todos |
| 2. Barra do topo e faixa | Abas e faixa no lugar da barra vertical de ferramentas | Computador e tablet |
| 3. Painéis e barra inferior | Painéis dos dois lados, linha de comando fixa, barra de status e tablet em retrato | Computador e tablet |
| 4. Celular | Ferramentas e abas embaixo, propriedades em folha que sobe, celular deitado | Celular |
| 5. Tela inicial e janelas | Tela inicial, novo desenho, exportar, configurações, atalhos e comandos | Todos |

## Fora de escopo (por enquanto)

O SketchCAD não tenta ser um CAD completo; estes itens ficam de fora da v1 e de próximos ciclos, salvo nova decisão.

- Modelagem 3D, sólidos e renderização.
- Versão para macOS e iOS.
- Colaboração em tempo real e contas de usuário na nuvem.
- Scripts e linguagens de automação (como AutoLISP).
- Hachuras avançadas, tabelas de materiais e folhas de impressão com carimbo.
- Compatibilidade total com DWG; o intercâmbio previsto é DXF, SVG e PNG, de forma limitada.
- Objetos desenhados e deformados sobre o plano de perspectiva: a grade de perspectiva entra só como guia.

## Roadmap priorizado

O lote 2 torna o app usável de verdade (salvar, abrir e trocar arquivos); o lote 3 acrescenta o pincel e a grade de perspectiva. O novo design (item 17) e o lote 4 (modificar, item 13) estão prontos. Os lotes 4, 5 e 6 (modificar, precisão, aparar e concordar) vêm da comparação com as ferramentas 2D essenciais do AutoCAD; os lotes 5 e 6 são os próximos; o lote 6 também recebe os blocos reutilizáveis (item 16). O restante segue por prioridade, ajustável conforme o uso real.

| # | Lote | Entrega | Por que agora | Critério de pronto |
| --- | --- | --- | --- | --- |
| 1 | 2 | Salvar e abrir arquivos `.skcad` (JSON legível), com salvamento automático opcional | Hoje os desenhos ficam só no armazenamento do app, o que não serve para desenhos grandes nem para compartilhar | Salvar, abrir e reabrir um desenho com todos os tipos de objeto, no Windows, Linux e Android, sem perder dados; o salvamento automático grava no mesmo arquivo cerca de 2 segundos após a alteração; desenhos antigos podem ser salvos em arquivo |
| 2 | 2 | Exportar DXF, SVG e PNG | Troca com outros CADs, corte e impressão, e compartilhar como imagem | Linha, círculo, arco e polilinha abrem em outro CAD com as mesmas medidas; PNG em 1x, 2x ou 4x, com fundo branco ou transparente, do desenho todo ou só da seleção |
| 3 | 2 | Importar DXF básico | Reaproveitar desenhos que já existem | Linha, círculo, arco, polilinha e camadas importados; o que for ignorado (texto, blocos, hachuras) aparece em um aviso |
| 4 | 3 | Pincel (traço livre) | Rascunhar à mão, com rapidez | Traço suavizado e simplificado, com cor, espessura e camada; espessura por pressão onde houver caneta; selecionar, mover, apagar e exportar; um dedo desenha e dois dedos movem no celular |
| 5 | 3 | Grade de perspectiva (guia) | Desenhar em perspectiva sem outra ferramenta | Perspectiva de 1 e 2 pontos com horizonte e planos ajustáveis por alças; snap nas interseções e travamento na direção dos pontos de fuga; a grade não sai na exportação, a menos que se escolha |
| 6 | Depois | Exportar PDF | Entregar o croqui a quem não tem o app | PDF em escala escolhida, com cotas legíveis |
| 7 | Depois | Ferramenta de texto | Anotar o desenho além das cotas | Texto editável, com tamanho e rotação, salvo e exportado |
| 8 | Depois | Cotas associadas ao objeto | Hoje a cota não acompanha o objeto movido | Mover ou editar um objeto atualiza as cotas ligadas a ele |
| 9 | Depois | Desempenho com muitos objetos | Evitar travar em desenhos reais | Fluidez com 5.000 objetos, definida por teste de desempenho |
| 10 | Pronto | Layout de tablet na vertical | Hoje usa o layout de desktop | Painéis e barras utilizáveis em tablet em retrato |
| 11 | Depois | Múltiplas folhas | Desenhos maiores | Alternar entre folhas |
| 12 | Pronto | Ícones definitivos | O conjunto do app é provisório e o novo já foi aprovado | Trocar os SVGs de `assets/icons` pelos do Figma |
| 13 | Pronto | Modificar: copiar e colar, mover com ponto base, girar, espelhar, escalar | Hoje só dá para arrastar e fazer offset; são os comandos mais usados de quem vem do AutoCAD | Selecionar, clicar no ponto base e no segundo ponto ou digitar o valor (`rotate 45`, `scale 2`), com prévia; opção de manter o original (cópia); Ctrl+C, Ctrl+V e Ctrl+D; vale para todos os tipos de objeto, e o retângulo ganha ângulo próprio para poder girar sem virar polilinha |
| 14 | 5 | Precisão: entrada numérica ao desenhar, rastreamento polar e snaps novos | O princípio 3 pede entrada numérica, e hoje a medida só é ajustada depois no painel | Campo junto ao cursor aceita `3000`, `3000<30`, `@500,200` e `x,y`; rastreamento polar com ângulos configuráveis (15°, 30°, 45°); snaps de perpendicular, tangente, quadrante e mais próximo |
| 15 | 6 | Aparar, estender, concordância e chanfro | Base do desenho de planta depois de linha e offset | Aparar e estender clicando no trecho, para linha, arco, círculo e polilinha; concordância com raio e chanfro entre duas linhas, depois entre linha e arco |
| 16 | 6 | Blocos reutilizáveis e, depois, porta e janela prontas (alcance a confirmar) | Reuso de peças; uma porta com largura ajustável acelera a planta simples; depende do girar, espelhar e escalar do lote 4 | A confirmar com o alcance. Proposta: criar, inserir e editar um bloco, com as cópias acompanhando o original; porta e janela com largura ajustável; sem editor de famílias |
| 17 | Pronto | Novo design da interface, em cinco etapas | O design foi aprovado e prepara o lugar das ferramentas dos lotes 4 a 6 | Telas do app iguais às do Figma no computador, tablet e celular, nos temas claro e escuro; todas as funções atuais continuam acessíveis; nenhum texto ou botão cortado a partir de 360 px de largura |

## Requisitos não funcionais

- **Desempenho:** pan e zoom a 60 quadros por segundo em desenhos de até 5.000 objetos em um PC comum (meta, ainda não medida).
- **Precisão:** geometria em mm com ponto flutuante de 64 bits; a exibição arredonda, o dado não.
- **Confiabilidade:** nenhum desenho pode ser perdido por fechar o app; desfazer e refazer cobrem toda edição.
- **Tamanho:** pacotes pequenos (hoje cerca de 10 MB no Linux, 12 MB no Windows e 25 MB no Android).
- **Qualidade de código:** `flutter analyze` sem erros e testes automáticos verdes a cada envio; build dos três sistemas no GitHub Actions.
- **Acessibilidade:** contraste legível nos dois temas e uso completo pelo teclado no desktop.
- **Privacidade:** o app funciona sem internet e não coleta dados; os desenhos ficam no dispositivo.

## Métricas de sucesso

Como o app não coleta dados, o sucesso é medido por testes com pessoas e pela qualidade do build, não por telemetria.

| Métrica | Meta | Como medir |
| --- | --- | --- |
| Tempo para desenhar e cotar uma planta simples (sala de 4 paredes com porta) | Menos de 5 minutos para um usuário novo | Teste com 3 a 5 pessoas |
| Comandos que o usuário descobre sozinho | Abrir a barra de comandos e usar 3 comandos sem ajuda | Observação do teste |
| Falhas ao salvar e reabrir | Zero perda de dados | Testes automáticos e teste manual nas 3 plataformas |
| Build verde | 100% dos envios para a branch principal | GitHub Actions |
| Satisfação | Nota média 4 de 5 após uma semana de uso | Pergunta simples aos testadores |

## Riscos e perguntas em aberto

O maior risco hoje é que o app ainda não foi usado por ninguém além do autor, então falhas de uso podem estar escondidas atrás de testes automáticos verdes.

| Risco | Impacto | Mitigação |
| --- | --- | --- |
| Poucos testes com usuários reais | Problemas de uso só aparecem tarde | Rodada de teste com 3 a 5 pessoas antes das novas funções |
| Desenhos salvos só no armazenamento do app | Perda de trabalho ao limpar dados ou trocar de aparelho | Resolvido no lote 2, com os arquivos `.skcad` |
| Desempenho com muitos objetos | Travamentos em desenhos reais | Teste de desempenho e estrutura espacial |
| Offset e cotas em casos extremos | Resultado errado ou aviso frequente | Mais testes de geometria e casos documentados |
| Dependência do CI para gerar as plataformas | Build quebra por mudança no Flutter | Fixar a versão do Flutter e revisar a cada atualização |

### Perguntas em aberto

- Quem é o primeiro usuário real além de você, e em qual plataforma ele vai testar?
- O macOS volta ao escopo em algum momento, e sob qual condição?

Decidido: o salvamento automático fica ligado por padrão.
