# Home — revisão de experiência para Mac

Atualizado em 12 de dezembro de 2026. Fonte atual: 0.10.0. Escopo: aplicativo pessoal de Lucas e Fernanda, primeiro nos Macs, com uma única base Godot. A integração dos ambientes foi concluída antes da revisão pessoal no Mac, conforme orientação de Lucas.

## Problemas que orientam a revisão

O Lucas relatou que a migração perdeu a proximidade com os padrões da Apple, que a luz parecia estourada e que zoom e caminhada não funcionavam. A interface anterior oferecia seletores flutuantes compactos, menus do sistema e ações relacionadas ao ambiente. A primeira interface Godot distribuiu comandos em várias faixas permanentes e misturou a navegação da cena com a seleção de móveis.

Foram consultados o `tools/macos/HouseToolbar.swift` preservado e o `src/App.tsx` no commit `7f52da2f8058088a1c78a056a194e92634ce25ea`. O retorno do usuário tem prioridade sobre o fato de testes anteriores terem passado: esses testes não comprovavam o uso físico do trackpad no Mac.

## Decisões implementadas na interface

| Decisão | Motivo | Comportamento esperado |
|---|---|---|
| Três grupos pequenos no topo | Preservar área para a casa e agrupar ações por finalidade | Ambiente e arquivo à esquerda; Explore/Edit ao centro; atmosfera e apresentação à direita |
| Explore e Edit explícitos | Evitar mover um móvel ao tentar navegar | Explore opera a câmera; Edit permite selecionar, arrastar e modificar móveis |
| Inspetor contextual | Mostrar propriedades quando elas são úteis | Aparece à direita somente no modo Edit com um móvel selecionado |
| Controles de câmera visíveis | Tornar zoom e caminhada descobríveis | Barra inferior com 3D, Plan, Walk, −, +, enquadramento e ajuda |
| Configurações sob demanda | Evitar uma faixa permanente para ações ocasionais | Cortinas, paredes, cobertura e porta ficam no painel Room settings |
| Day, Evening e Night | Dar nomes claros a atmosferas distintas | O controle comunica o estado do ambiente, incluindo restauração pelo histórico |
| Layouts no menu Home | Reduzir comandos de arquivo competindo com o 3D | Abrir, salvar e exportar continuam disponíveis; a edição também tem salvamento automático |
| Modo de visualização limpa | Permitir aproveitar a cena em tela cheia | Tab recolhe os grupos e mantém um botão visível para restaurá-los |
| Diagnóstico separado do uso cotidiano | Evitar informação técnica dominando a cena | Performance fica no menu ou em F3 e começa oculto |
| Ações no próprio objeto | Tornar o ambiente explorável sem acrescentar outro painel permanente | Clique curto liga/desliga a luminária ou o conjunto TV/soundbar e abre/fecha a cortina; uma dica discreta junto ao ponteiro mostra a ação |
| Confirmações compactas | Dar retorno sem cobrir uma faixa desnecessária da casa | Mensagens curtas ajustam sua largura ao texto; erros maiores quebram em linhas e permanecem visíveis por mais tempo |

A paleta neutra, tipografia de sistema, hierarquia de texto, espaçamento e ícones discretos apoiam essas decisões. Não há alegação de que os controles Godot sejam controles AppKit ou reproduzam o material Liquid Glass do sistema.

## Entrada e prevenção de conflitos

Na revisão 0.10, a câmera passou a compartilhar o limiar de seis pixels do clique nos objetos. Pequenos tremores não deslocam mais a vista ao ligar uma luz. O movimento horizontal do trackpad desloca Explore/Plan e gira Walk; uma deriva vertical pequena não vira zoom. Option/Alt + trackpad preserva a orientação superior da planta. O zoom de Walk converge suavemente para o campo de visão solicitado, mantendo os limites de 40–80 graus e cancelando movimento pendente ao perder foco.

O gate nativo de 0.9 identificou um conflito real: Control + 3 no macOS era interpretado como o atalho simples de Edit. O bloqueio agora examina Control, Command/Meta e Option/Alt individualmente; salvar/abrir/desfazer continuam usando o modificador próprio da plataforma. Cliques modificados também não operam os dispositivos. A correção amplia os testes existentes, sem remover o gate que encontrou o problema.

O canvas que contém os controles não intercepta eventos. A interface informa à câmera e à seleção de móveis quais retângulos visíveis estão ocupados. Painéis ocultos deixam de bloquear a cena. Menus, ajuda e diálogos informam quando a entrada da câmera deve ficar suspensa.

Botões acionados com o mouse não retêm o foco de navegação. Ao fechar seletores, o foco é liberado, enquanto campos de um diálogo aberto continuam recebendo texto normalmente. A rolagem de um painel não deve também aproximar a câmera. A cortina conserva o ciclo de prévia durante o arrasto, uma confirmação ao soltar e cancelamento sem criar uma edição extra.

O modo de caminhada apresenta os comandos de edição de móveis como indisponíveis. A ajuda explica os gestos e atalhos dentro do app; o usuário não precisa consultar documentação externa para começar.

## Objetos que respondem ao clique

A ação acontece ao soltar o botão sobre o mesmo objeto. Um deslocamento de 6 pixels já caracteriza arrasto; retornar ao ponto inicial não transforma esse gesto em clique. Space, modificadores, rolagem, gestos de trackpad, mudança de ambiente, perda de foco e abertura de diálogos cancelam uma ativação pendente. O clique de um abajur em Edit também o seleciona; arrastar continua movendo somente o móvel. Os atalhos existentes de câmera, incluindo Q/E, permanecem disponíveis.

Os volumes de interação pertencem às peças reais. Uma parede ou móvel visível impede acionar o que está atrás; a seção invisível de uma parede rebaixada não bloqueia a vista superior. A cortina tem dois alvos que acompanham o tecido: o vão aberto não funciona como um botão invisível. A dica próxima ao ponteiro não intercepta cliques ou rolagem e acompanha a visibilidade da interface.

Cada luminária tem uma escolha independente, persistida somente depois de uma intervenção. Sem essa escolha, acompanha Day/Evening/Night; uma luz explicitamente desligada permanece desligada ao trocar a atmosfera. TV, soundbar e backlight compartilham um único estado e uma única entrada no histórico. Tela, indicador e notas dão retorno imediato; as notas representam o estado ligado, sem reprodução de áudio nesta etapa.

Desfazer/refazer e salvar/abrir incluem essas escolhas. Layouts anteriores continuam válidos e recebem os padrões de dispositivos automáticos/desligados. O isolamento de um cômodo esconde os alvos de ambientes sem relação com ele, preservando suas escolhas para quando o usuário retornar. As peças do pátio ou jardim mantidas como contexto pelas janelas continuam ligadas à sua geometria visível.

## Continuidade entre os ambientes

Os modelos revisados de cozinha, quartos, escritório, jardim e garagem mantêm a mesma planta, os mesmos identificadores e as posições salvas. A mudança de qualidade do modelo não exige remontar um layout existente nem aprender outra forma de navegar. Banheiros e circulação conservam a geometria original com refinamento de acabamentos.

Isolar um cômodo continua deixando ver o exterior correspondente pelas aberturas: pátio a partir da cozinha e ala principal; jardim de inverno a partir do escritório, hóspedes e corredor. Isso preserva a orientação espacial e evita que uma janela pareça abrir para um fundo vazio. Cômodos sem relação permanecem ocultos.

Os vidros deixam a iluminação entrar, mas continuam sendo uma barreira física. A entrada em Walk procura uma posição com piso de apoio e espaço para o corpo, em vez de reutilizar uma posição de câmera de fotografia que possa estar dentro de um móvel. Os treze ambientes passaram nessa verificação de entrada; isso ainda não comprova a navegação completa em todas as rotas ou o conforto do trackpad no Mac.

As **60 luminárias registradas** mantêm o acionamento por clique e os estados salvos, inclusive quando seu modelo é substituído. A luz difusa das seis aberturas acompanha Day/Evening/Night e não funciona como uma luminária com interruptor. Fechar a cortina da sala não escurece os demais cômodos. Não foram acrescentados painéis ou controles técnicos para esses ajustes de material e iluminação.

A integração dos seis ambientes está concluída. A revisão interna corrigiu as manchas pretas que ocultavam o acabamento de vidros, cooktop e carrocerias nas capturas da engine. A correção preserva cores, transparência, rugosidade, metais e os mapas de detalhe dos tecidos. O usuário continua explorando a mesma casa pelos mesmos controles; a revisão nos Macs permanece para depois desta entrega.

## Tela cheia

A preferência de tela cheia é implementada na camada da janela. A UI oferece um controle para entrar e sair, preserva os grupos junto às bordas e mantém as ações essenciais acessíveis. A abertura inicial em tela cheia atende ao pedido explícito do Lucas; as próximas aberturas devem respeitar sua preferência salva.

A [orientação de tela cheia da Apple](https://developer.apple.com/design/human-interface-guidelines/going-full-screen) recomenda usar o comportamento do sistema, conservar acesso às ações importantes e permitir retornar da experiência. O projeto não deve trocar o modo de vídeo do monitor ou impedir a navegação normal pelo macOS.

## Evidência e limites da validação

### Acabamento global de 0.10

**Graphics & performance** fica no menu Home ou em F3 e começa oculto. Detailed preserva a apresentação anterior; Balanced reduz a resolução 3D e o orçamento dos reflexos; Quiet reduz também o limite para 30 FPS e desliga o efeito de oclusão de tela. A escolha é particular de cada Mac, sem alterar um layout compartilhado. A UI continua em resolução integral.

As leituras do painel são marcadas **Live**. A gravação de 30 segundos tem preparação, progresso, pausa, cancelamento e confirmação; Copy/Export só ficam ativos quando existe relatório concluído. Trocar de ambiente/perfil é registrado no contexto da medição. Menus e janelas modais pausam a coleta; o usuário pode continuar navegando com o painel aberto. Não são apresentados resultados inventados para memória indisponível, tempo de GPU ou temperatura. As regras estão em [PERFORMANCE-RECORDER.md](PERFORMANCE-RECORDER.md).

A captura real em 1000 × 680 revelou que a referência fixa de 1440 × 900 diminuía demais as letras, embora o teste antigo isolado de HUD passasse. A referência agora acompanha janelas menores, preservando a escala anterior nas maiores. O teste novo usa CanvasItems/Expand de produção e entrega cliques em coordenadas reais da janela: 1000 × 680 e 1440 × 900 mantêm escala 1:1; 2880 × 1800 conserva a escala 2× anterior. Isso não comprova comportamento físico em Retina; remove a redução observada na captura de janela pequena.

O espelho oval da penteadeira passa a mostrar o quarto usando sua face original e o mesmo buffer dos banheiros. Os quatro espelhos continuam disputando um único reflexo ativo. A iluminação base foi mantida após inspeção; a revisão não diminuiu indiscriminadamente a exposição dos ambientes já suaves.

Os resultados consolidados atuais estão em [VALIDATION.md](VALIDATION.md). As evidências abaixo descrevem também as etapas anteriores, preservando a distinção entre resultados históricos e atuais.

`tests/test_hud.gd` executa o HUD no Godot com eventos de entrada reais da engine. Verifica cliques em zoom e cor, passagem de rolagem entre UI e cena, Explore/Edit, seleção contextual, ajuda, restauração dos controles, legibilidade das mensagens de erro e limites de layout em 1000 × 680 e 1440 × 900. `tests/test_devices.gd` verifica cliques efetivamente despachados na engine, arrasto iniciado sobre um abajur, obstrução física, controle da cortina e da TV, salvamento e histórico. `tests/test_light_fixtures.gd` e `tests/test_media.gd` verificam emissão individual, transições e pausa dos dispositivos. `tests/test_curtains.gd` continua verificando a prévia, confirmação e cancelamento dos gestos da cortina.

Na etapa 0.8, `tests/test_room_presentation.gd` passou 191 verificações de identidade dos ambientes, acabamento sem deslocamento dos pisos, contexto pelas janelas, iluminação difusa independente da cortina e entrada de caminhada com física real. A suíte também protege a correção de filtragem e a preservação dos materiais PBR e dos mapas de tecido. As suítes da cozinha, dos ambientes privados e dos exteriores verificam os recursos importados e os espaços físicos dos novos modelos. O gate consolidado final passou **1.991 verificações distintas em 18 suítes**, além da repetição de **70 verificações com quadros lentos**, sem falhas. A correção dos artefatos observados está concluída; o pacote universal 0.8.0 foi exportado e verificado; a publicação remota ainda está pendente. A aceitação visual nativa continua reservada aos Macs.

Capturas reais da engine em 1440 × 900 foram revisadas nos estados Explore e Edit. Essa revisão confirmou a separação entre grupos e a quebra do nome do sofá no inspetor, além de motivar a redução da mensagem inferior e um rótulo mais claro para a escolha de cor personalizada. A captura usa renderização de software em modo Compatibility; ela permite avaliar a composição da UI, sem comprovar aparência ou desempenho da renderização nativa no Mac.

As [capturas dos seis ambientes da etapa 0.8](rooms/README.md) registram o app de produção em 1440 × 900 com Forward+ e Vulkan por software, sem substituir geometria, materiais ou iluminação para a imagem. Elas documentam a continuidade da casa e os acabamentos corrigidos, mantendo a mesma limitação em relação à aparência e ao desempenho nativos.

Esses testes não medem conforto no trackpad físico, legibilidade em todos os monitores ou integração com VoiceOver. A revisão visual e a avaliação de navegação nos Macs ficam para depois da rodada dos ambientes, conforme solicitado, e continuam necessárias antes de considerar a experiência concluída. A interface atual prioriza navegação por atalhos de cena; uma revisão específica de acesso completo por teclado e tecnologia assistiva permanece um trabalho separado.

## Referências de design

- [Apple — Toolbars](https://developer.apple.com/design/human-interface-guidelines/toolbars): priorizar comandos frequentes, manter agrupamentos coerentes e oferecer uma forma confiável de restaurar controles ocultos.
- [Apple — Sidebars](https://developer.apple.com/design/human-interface-guidelines/sidebars): ponderar o espaço ocupado por painéis persistentes quando o conteúdo visual precisa de destaque.
- [Apple — Going full screen](https://developer.apple.com/design/human-interface-guidelines/going-full-screen): manter comportamento familiar da plataforma e ações essenciais acessíveis.
- Vídeo de referência fornecido pelo Lucas, `ssstwitter.com_1797033893133(1).mp4`: alvo de acabamento do 3D e de coerência entre materiais, iluminação e aproximação da câmera. A interface do editor mostrado no vídeo não define os fluxos do Home.
