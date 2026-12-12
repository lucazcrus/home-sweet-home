# Home — revisão de experiência para Mac

Atualizado em 12 de dezembro de 2026. Fonte atual: 0.12.0. Escopo: aplicativo pessoal de Lucas e Fernanda, primeiro nos Macs, com uma única base Godot. A integração e o acabamento dos ambientes vêm antes da revisão e medição pessoal no Mac, conforme orientação de Lucas. A interface continua em inglês.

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
| Configurações sob demanda | Evitar uma faixa permanente para ações ocasionais | Cortinas, Weather, paredes, cobertura e porta ficam no painel Room settings |
| Day, Evening e Night | Separar a escolha de horário do clima | O controle comunica a iluminação do horário, incluindo restauração pelo histórico |
| Clear, Cloudy e Rain | Permitir escolher a atmosfera local sem alterar o horário | Weather oferece três opções explícitas; a escolha acompanha salvar/abrir e desfazer/refazer |
| Layouts no menu Home | Reduzir comandos de arquivo competindo com o 3D | Abrir, salvar e exportar continuam disponíveis; a edição também tem salvamento automático |
| Modo de visualização limpa | Permitir aproveitar a cena em tela cheia | Tab recolhe os grupos e mantém um botão visível para restaurá-los |
| Diagnóstico separado do uso cotidiano | Evitar informação técnica dominando a cena | Performance fica no menu ou em F3 e começa oculto |
| Ações no próprio objeto | Tornar o ambiente explorável sem acrescentar outro painel permanente | Clique curto opera luminárias, TV/soundbar, cortina, três peças do banheiro da suíte e seis gavetas da cozinha/closet; uma dica discreta junto ao ponteiro mostra a ação |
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

Cada luminária tem uma escolha independente, persistida somente depois de uma intervenção. Sem essa escolha, acompanha Day/Evening/Night; uma luz explicitamente desligada permanece desligada ao trocar o horário ou o clima, inclusive durante uma transição. TV, soundbar e backlight compartilham um único estado e uma única entrada no histórico. Tela, indicador e notas dão retorno imediato; as notas representam o estado ligado, sem reprodução de áudio nesta etapa.

Desfazer/refazer e salvar/abrir incluem essas escolhas. Layouts anteriores continuam válidos e recebem os padrões de dispositivos automáticos/desligados. O isolamento de um cômodo esconde os alvos de ambientes sem relação com ele, preservando suas escolhas para quando o usuário retornar. As peças do pátio ou jardim mantidas como contexto pelas janelas continuam ligadas à sua geometria visível.

### Três ações no banheiro da suíte

| Peça visível | Ação | Estado inicial e de layouts antigos |
|---|---|---|
| Porta de vidro do box | Abrir/fechar em torno da dobradiça existente | Aberta, na posição original do modelo |
| Gaveta inferior da bancada | Abrir/fechar com movimento linear | Fechada |
| Torneira da cuba | Ligar/desligar o pequeno fluxo e as ondulações na cuba | Desligada |

As três ações seguem o mesmo clique curto e a mesma dica dos demais objetos. O alvo da torneira fica no misturador real; clicar no armário não liga a água. A gaveta superior, o vaso e os outros comandos hidráulicos continuam sem ação nesta etapa. O efeito de água é visual e limitado à cuba, sem áudio ou simulação hidráulica.

Porta e gaveta movem sua geometria e colisão juntas e aceitam inversão a partir da posição atual. Antes de iniciar, verificam o percurso contra móveis e a pessoa em Walk. Um bloqueio recusa o pedido e explica o motivo em uma mensagem compacta. Se um obstáculo entrar durante o movimento, a peça pausa na última posição segura e continua quando o espaço é liberado. O alvo solicitado é preservado quando o cômodo fica oculto ou o app perde foco.

Os estados têm identificadores estáveis e participam do histórico e do layout. Uma restauração bloqueada não altera parcialmente luzes, clima ou as outras peças e não consome a entrada de desfazer/refazer. Abrir um arquivo avalia as posições dos móveis propostas nesse arquivo antes de aplicar as mudanças: mover um bloqueio para fora pode liberar o percurso, enquanto inserir um móvel no percurso impede a importação. O usuário recebe o motivo e conserva a casa atual. A documentação de [interações do banheiro](bathrooms/INTERACTIONS.md) delimita essa checagem conservadora.

### Gavetas da cozinha e do closet

As três frentes centrais da ilha e as três gavetas do closet usam o mesmo clique curto. Cada uma mostra uma dica com seu nome e a ação disponível: abrir ou fechar. A ilha abre 34 cm para o corredor; o closet abre 28 cm. Não existe outro painel permanente para esses controles. A ajuda inclui gavetas e torneiras entre os objetos utilizáveis.

As frentes e os puxadores conservam seu desenho e posição quando fechados. Ao abrir, aparece um interior oco com laterais, fundo e traseira modelados. Essa profundidade faz parte do próprio objeto, inclusive na colisão, e acompanha o movimento reversível. As demais frentes da ilha e os eletrodomésticos continuam fixos; o ponteiro só indica uma ação onde ela existe.

Os nove estados de peças interativas (três do banheiro e seis gavetas) são independentes. Um layout 0.11 mantém suas escolhas antigas e recebe as novas gavetas fechadas. Cliques, desfazer/refazer, importação e salvamento passam pelo mesmo controlador; obstruções não provocam uma importação parcial. A checagem também considera as outras peças móveis com suas medidas reais, para não confundir a pequena folga entre gavetas com uma colisão. O contrato está em [cabinetry/README.md](cabinetry/README.md).

## Clima local e movimento exterior

**Room settings → Weather** contém **Clear**, **Cloudy** e **Rain**. O usuário pode combinar qualquer opção com Day, Evening ou Night. A interface trata o clima como uma escolha local da cena; não comunica uma previsão, não consulta localização e não apresenta esses estados como condições reais da casa.

Clear preserva a iluminação base revisada. Cloudy e Rain suavizam a luz direta e mudam céu e preenchimento das janelas, mantendo o horário, a exposição base e as escolhas manuais das luminárias. A transição dá continuidade à cena sem alterar o estado explícito de uma luz. Alterar o clima é uma edição do ambiente, com salvar/abrir e desfazer/refazer. Um layout anterior sem esse campo usa Clear.

A chuva aparece somente no pátio/piscina, jardim de inverno e jardim frontal. Os três volumes têm margens em relação a paredes, vidros e coberturas; tirar paredes ou teto da apresentação não faz chover nos interiores. Ao isolar um cômodo, o clima permanece no exterior visível pelas suas aberturas. Não há chuva dentro da garagem coberta, molhamento dos materiais, respingos ou áudio nesta etapa. Os limites exatos estão em [WEATHER.md](WEATHER.md).

A vegetação selecionada no exterior e no jardim de inverno recebe uma brisa discreta com as bases ancoradas. O movimento conserva cor, mapas de material, normais e sombras, e não transforma vasos internos ou superfícies alheias em objetos animados. O deslocamento máximo é 18 mm, reduzido em Clear e Cloudy. Detailed e Balanced limitam as atualizações de fase a 30 por segundo; **Quiet mantém a vegetação estática**. A chuva permanece disponível em Quiet, com até 160 traços em vez dos 600 de Detailed ou 400 de Balanced. Efeitos ocultos ou em segundo plano interrompem suas atualizações. Esses são orçamentos de recursos, sem promessa de FPS nos Macs. [VEGETATION.md](VEGETATION.md) registra os quatro conjuntos participantes.

Os espelhos conservam um único reflexo ativo e os limites de 15, 12 ou 8 atualizações por segundo conforme o perfil. Mesmo com a câmera parada, chuva, folhas ou peças interativas podem exigir uma atualização quando seus limites de movimento interceptam o campo da câmera refletida. Esse teste de frustum é conservador: pode incluir um objeto encoberto por outro e não representa uma análise completa de oclusão. Sem movimento relevante ou transição, o reflexo volta ao cache; esconder o espelho ou colocar o app em segundo plano interrompe os pedidos.

## Continuidade entre os ambientes

Os modelos revisados de cozinha, quartos, escritório, jardim, garagem, banheiros e closet mantêm a mesma planta, os identificadores existentes e as posições salvas. A mudança de qualidade do modelo não exige remontar um layout existente nem aprender outra forma de navegar. Os componentes móveis do banheiro, da ilha e do closet são separados dos mesmos modelos, mantendo sua implantação. A circulação e os demais contextos preservados continuam identificados como tal.

Isolar um cômodo continua deixando ver o exterior correspondente pelas aberturas: pátio a partir da cozinha e ala principal; jardim de inverno a partir do escritório, hóspedes e corredor. Isso preserva a orientação espacial e evita que uma janela pareça abrir para um fundo vazio. Cômodos sem relação permanecem ocultos.

Os vidros deixam a iluminação entrar, mas continuam sendo uma barreira física. A entrada em Walk procura uma posição com piso de apoio e espaço para o corpo, em vez de reutilizar uma posição de câmera de fotografia que possa estar dentro de um móvel. Os treze ambientes passaram nessa verificação de entrada; isso ainda não comprova a navegação completa em todas as rotas ou o conforto do trackpad no Mac.

As **62 luminárias registradas** mantêm o acionamento por clique e os estados salvos, inclusive quando seu modelo é substituído. A luz difusa das seis aberturas acompanha horário e clima e não funciona como uma luminária com interruptor. Fechar a cortina da sala não escurece os demais cômodos. Os lavabos e o closet conservam sua luz automática suave de tarefa durante Day, respeitando uma escolha explícita de Off. Não foram acrescentados controles técnicos de material ou iluminação ao fluxo cotidiano.

A integração dos seis ambientes está concluída. A revisão interna corrigiu as manchas pretas que ocultavam o acabamento de vidros, cooktop e carrocerias nas capturas da engine. A correção preserva cores, transparência, rugosidade, metais e os mapas de detalhe dos tecidos. O usuário continua explorando a mesma casa pelos mesmos controles; a revisão nos Macs permanece para depois desta entrega.

## Tela cheia

A preferência de tela cheia é implementada na camada da janela. A UI oferece um controle para entrar e sair, preserva os grupos junto às bordas e mantém as ações essenciais acessíveis. A abertura inicial em tela cheia atende ao pedido explícito do Lucas; as próximas aberturas devem respeitar sua preferência salva.

A [orientação de tela cheia da Apple](https://developer.apple.com/design/human-interface-guidelines/going-full-screen) recomenda usar o comportamento do sistema, conservar acesso às ações importantes e permitir retornar da experiência. O projeto não deve trocar o modo de vídeo do monitor ou impedir a navegação normal pelo macOS.

## Evidência e limites da validação

### Navegação, apresentação e desempenho local

**Graphics & performance** fica no menu Home ou em F3 e começa oculto. Detailed preserva o orçamento visual revisado; Balanced reduz a resolução 3D e o orçamento dos reflexos; Quiet reduz também o limite para 30 FPS, desliga o efeito de oclusão de tela e deixa a vegetação parada. A contagem de chuva acompanha o perfil. A escolha é particular de cada Mac, sem alterar um layout compartilhado. A UI continua em resolução integral.

As leituras do painel são marcadas **Live**. A gravação de 30 segundos tem preparação, progresso, pausa, cancelamento e confirmação; Copy/Export só ficam ativos quando existe relatório concluído. Trocar de ambiente/perfil é registrado no contexto da medição. Menus e janelas modais pausam a coleta; o usuário pode continuar navegando com o painel aberto. Não são apresentados resultados inventados para memória indisponível, tempo de GPU ou temperatura. As regras estão em [PERFORMANCE-RECORDER.md](PERFORMANCE-RECORDER.md).

A captura real em 1000 × 680 revelou que a referência fixa de 1440 × 900 diminuía demais as letras, embora o teste antigo isolado de HUD passasse. A referência agora acompanha janelas menores, preservando a escala anterior nas maiores. O teste novo usa CanvasItems/Expand de produção e entrega cliques em coordenadas reais da janela: 1000 × 680 e 1440 × 900 mantêm escala 1:1; 2880 × 1800 conserva a escala 2× anterior. Isso não comprova comportamento físico em Retina; remove a redução observada na captura de janela pequena.

O espelho oval da penteadeira passa a mostrar o quarto usando sua face original e o mesmo buffer dos banheiros. Os quatro espelhos continuam disputando um único reflexo ativo. A iluminação base foi mantida após inspeção; a revisão não diminuiu indiscriminadamente a exposição dos ambientes já suaves.

### Evidência atual e publicação

O último `main` remoto confirmado é `e782c57`, da fonte 0.10. O [fluxo 48991619894](https://github.com/lucazcrus/home-sweet-home/actions/runs/48991619894) passou no gate Godot nativo e na verificação de assinatura; depois falhou porque os argumentos de `lipo` estavam na ordem errada na verificação do binário universal. A correção local `0495937` está pronta. A tentativa real de gravação pelo conector retornou HTTP 403, e o navegador não estava autenticado. A fonte 0.12, incluindo a etapa 0.11 e essa correção, ainda não tem uma nova publicação confirmada. Isso também não confirma atualização da pasta local ou do Home.app em nenhum dos Macs.

`tests/test_atmosphere.gd` verifica as nove combinações de horário e clima, a preservação da base Clear e das escolhas manuais de luz, e o agendamento de reflexos com a câmera refletida real e limites dentro/fora do seu campo. Também verifica os controles Weather no canvas de produção em 1000 × 680. `tests/test_weather.gd` e `tests/test_vegetation.gd` protegem os volumes exteriores, os perfis, a pausa e os materiais; `tests/test_fixtures.gd` e `tests/test_environment_integration.gd` cobrem as peças reais, obstruções, importações propostas, cliques, histórico e persistência. São verificações da engine e do contrato de recursos, não uma medição da GPU, do trackpad ou do uso prolongado no Mac.

Os resultados consolidados atuais estão em [VALIDATION.md](VALIDATION.md). As evidências abaixo descrevem também as etapas anteriores, preservando a distinção entre resultados históricos e atuais.

`tests/test_hud.gd` executa o HUD no Godot com eventos de entrada reais da engine. Verifica cliques em zoom e cor, passagem de rolagem entre UI e cena, Explore/Edit, seleção contextual, ajuda, restauração dos controles, legibilidade das mensagens de erro e limites de layout em 1000 × 680 e 1440 × 900. `tests/test_devices.gd` verifica cliques efetivamente despachados na engine, arrasto iniciado sobre um abajur, obstrução física, controle da cortina e da TV, salvamento e histórico. `tests/test_light_fixtures.gd` e `tests/test_media.gd` verificam emissão individual, transições e pausa dos dispositivos. `tests/test_curtains.gd` continua verificando a prévia, confirmação e cancelamento dos gestos da cortina.

Na etapa 0.8, `tests/test_room_presentation.gd` passou 191 verificações de identidade dos ambientes, acabamento sem deslocamento dos pisos, contexto pelas janelas, iluminação difusa independente da cortina e entrada de caminhada com física real. A suíte também protege a correção de filtragem e a preservação dos materiais PBR e dos mapas de tecido. As suítes da cozinha, dos ambientes privados e dos exteriores verificam os recursos importados e os espaços físicos dos novos modelos. O gate daquela etapa passou **1.991 verificações distintas em 18 suítes**, além da repetição de **70 verificações com quadros lentos**, sem falhas. A correção dos artefatos e o pacote universal 0.8.0 foram verificados naquele momento. Esses resultados históricos não descrevem o gate ou a publicação atuais; a aceitação visual nativa continua reservada aos Macs.

Capturas reais da engine em 1440 × 900 foram revisadas nos estados Explore e Edit. Essa revisão confirmou a separação entre grupos e a quebra do nome do sofá no inspetor, além de motivar a redução da mensagem inferior e um rótulo mais claro para a escolha de cor personalizada. A captura usa renderização de software em modo Compatibility; ela permite avaliar a composição da UI, sem comprovar aparência ou desempenho da renderização nativa no Mac.

As [capturas dos seis ambientes da etapa 0.8](rooms/README.md) registram o app de produção em 1440 × 900 com Forward+ e Vulkan por software, sem substituir geometria, materiais ou iluminação para a imagem. Elas documentam a continuidade da casa e os acabamentos corrigidos, mantendo a mesma limitação em relação à aparência e ao desempenho nativos.

Esses testes não medem conforto no trackpad físico, legibilidade em todos os monitores ou integração com VoiceOver. A revisão visual e a avaliação de navegação nos Macs ficam para depois da rodada dos ambientes, conforme solicitado, e continuam necessárias antes de considerar a experiência concluída. A interface atual prioriza navegação por atalhos de cena; uma revisão específica de acesso completo por teclado e tecnologia assistiva permanece um trabalho separado.

## Referências de design

- [Apple — Toolbars](https://developer.apple.com/design/human-interface-guidelines/toolbars): priorizar comandos frequentes, manter agrupamentos coerentes e oferecer uma forma confiável de restaurar controles ocultos.
- [Apple — Sidebars](https://developer.apple.com/design/human-interface-guidelines/sidebars): ponderar o espaço ocupado por painéis persistentes quando o conteúdo visual precisa de destaque.
- [Apple — Going full screen](https://developer.apple.com/design/human-interface-guidelines/going-full-screen): manter comportamento familiar da plataforma e ações essenciais acessíveis.
- Vídeo de referência fornecido pelo Lucas, `ssstwitter.com_1797033893133(1).mp4`: alvo de acabamento do 3D e de coerência entre materiais, iluminação e aproximação da câmera. A interface do editor mostrado no vídeo não define os fluxos do Home.
