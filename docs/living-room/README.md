# Piloto Blender na sala de estar e jantar

Branch local `dev/living-room-blender`, criada sobre o checkout de trabalho com as alterações locais em andamento. Sem publicação ou infraestrutura externa.

## Rodar no Mac

Com Node 24 e as dependências do checkout instaladas:

```sh
npm run dev
```

- [Original](http://127.0.0.1:5173/?perf) e [piloto](http://127.0.0.1:5173/?perf&living=pilot).
- Selecione **Living and dining** em **Isolate room** e clique em **Walkthrough** para reproduzir o enquadramento. Use **Day** e **Night** para alternar a iluminação dinâmica.
- O GLB acompanha o checkout. Para regenerá-lo com o Blender instalado, rode `sh tools/living-room/build.sh`. Use `BLENDER_BIN` se o executável estiver em outro caminho. A exportação foi executada no Blender 5.3.1.

## Auditoria e escopo

| Área | Estado encontrado |
| --- | --- |
| Arquitetura | `src/architecture.json`, gerador `gerar-modelo.mjs` e `public/casa-modelo.json`. O JSON representa o modelo-base em metros, com peças construídas no navegador. O checkout também contém uma exportação Collada local. |
| Geometria e móveis | A sala combina estrutura parametrizada, decoração por cômodo em `reference-scenes.ts` e móveis editáveis com IDs estáveis, gerados por `scene-assets.ts` e `reference-furniture.ts`. O modelo medido é aproximado. |
| Materiais e assets | O código já gera superfícies procedurais, UVs por metro e ambientes diurno e noturno. Não encontrei `.blend` ou `.glb` de origem na pasta do projeto. Fotos e referências locais permanecem fora do app. |
| Navegação | O viewer usa OrbitControls e um controlador para orbitar, arrastar, aproximar, enquadrar, caminhar e selecionar móveis. Há vistas 3D, planta, fachada e piscina, além de isolamento por cômodo. O editor salva o arranjo no navegador. |
| Renderização | Já havia batching, oclusão em cache, resolução adaptativa, shadow maps sob invalidação e um benchmark de órbita em `?perf`. |

A mesa de centro `living-coffee` foi escolhida para testar o caminho completo sem remodelar a sala. O exportador Node deriva as peças, coordenadas locais, normais e UVs do mesmo construtor da cena existente. O Python importa a mesa no Blender, aplica o acabamento PBR de carvalho acetinado com textura de cor embutida, rugosidade e clearcoat, e exporta glTF 2.0 binário. A versão GLB inclui os acessórios da mesa, com materiais mais simples para o livro e a vela.

O Three.js carrega o asset local com GLTFLoader ao entrar no cômodo com a opção ligada. O wrapper reaplica as mesmas coordenadas, rotação e ID usados pelo editor. Uma mudança de posição ou rotação usa o mesmo asset. Um exemplar alterado em dimensões, nome ou material usa o gerador existente, assim como a vista de toda a casa e falhas de carregamento. O app reutiliza as luzes, sombras e transição Day/Night existentes. O Blender exporta a geometria e os materiais, com a iluminação calculada na cena web.

O GLB tem 498.512 bytes, três primitivas e 4.584 triângulos. O total de triângulos por peça e os limites locais de cada peça foram comparados com o arquivo de entrada e coincidiram dentro de 1 µm. Ao isolar a sala, o viewer descarta o cálculo do frustum da água oculta. Mantém o loop leve de controles para teclado e amortecimento, e o compositor desenha sob demanda após interações, transições ou mudanças de qualidade. A resolução adaptativa volta à qualidade normal após o movimento mesmo quando nenhum outro evento solicita um quadro.

## Capturas e validação

| Iluminação | Original | Piloto |
| --- | --- | --- |
| Dia | [Captura](before-day.png) | [Captura](after-day.png) |
| Noite | [Captura](before-night.png) | [Captura](after-night.png) |

O teste de navegador confirmou que a mesa importada aparece na sala, que a representação original retorna ao trocar de cômodo e que a versão existente continua disponível quando a requisição do GLB falha. O build e os 45 testes passaram, assim como as verificações do modelo e de circulação.

Em 9 de dezembro de 2026, medi três órbitas de 8 s por versão com o controle de `?perf`, de dia, em **Walkthrough** na sala isolada. O ambiente foi Arc/Chromium 158.0.8127.37 em modo headless, Apple M1 Pro via ANGLE/Metal, viewport de 1440 × 900 e buffer do canvas de 2160 × 1203. As versões usaram o mesmo código do viewer e diferiram pelo parâmetro de ativação do GLB.

| Métrica | Original | Piloto |
| --- | ---: | ---: |
| FPS, média por medição | 60,0 nas três | 60,0 nas três |
| p95 de intervalo entre quadros | 16,7 ms | 16,7–16,8 ms |
| Tempo de CPU do compositor | 1,0–1,1 ms | 1,4–1,6 ms |
| Chamadas de desenho por quadro | 78 | 78 |
| Triângulos por quadro, arredondados | 110 mil | 110 mil |
| Chamadas em 2 s de repouso após estabilização | 0 | 0 |

O teste atingiu 60 FPS nas duas versões, com alguns décimos de milissegundo a mais de CPU no piloto. A cadência observada limita a comparação de FPS. Não medi memória de GPU ou latência de carregamento. O Vite mantém o aviso de tamanho do pacote principal na produção.

## Controle local do pendente

Em **Living and dining**, use uma vista 3D ou **Walkthrough**, clique no pendente ou no ícone sobre ele e ajuste **Pendant power** ou **Brightness**. O atalho **Esc** fecha o cartão. Na planta, o cartão fica oculto para liberar a navegação.

O preset **Dinner** usa uma luz quente direcional voltada para a mesa e reduz a contribuição das outras luzes da sala. A cúpula e os móveis usam a geometria existente. **Dinner** vale dentro da sala isolada. Ao sair, o viewer usa o modo generalista **Day** ou **Night** que estava ativo. Alterações manuais ficam na sessão e reaplicar um preset restaura seus níveis. A comparação acima registra o piloto de material anterior a este controle.

[Captura do Dinner com o controle aberto](dinner.png).

## Contrato de simulação

`src/lighting-simulation.ts` recebe comandos e devolve estado, sem dependência de DOM, WebGL, rede ou persistência. O viewer recebe esse estado e interpola a luz. O editor continua responsável pelos móveis e pelo arquivo do projeto.

| Campo | Contrato v1 |
| --- | --- |
| Estado inicial | `{"version":1,"preset":"day","ambientMode":"day","pendantLevel":null}` |
| Preset | `{"type":"apply-preset","preset":"dinner"}`. Valores aceitos são `day`, `night` e `dinner`. Um preset limpa qualquer ajuste manual. |
| Intensidade | `{"type":"set-light-level","id":"living.dining-pendant","level":35}`. Aceita número finito, arredondado e limitado entre 0 e 100. Zero desliga a luz. `null` no estado segue o nível do preset. |
| Escopo | Dinner usa a sala isolada, com nível padrão de 82%. O modo global anterior é preservado. O ajuste manual controla o mesmo pendente enquanto durar a sessão. |
| Resultado | Comando inválido ou nível idêntico preserva o estado. Aceitar um comando atualiza o controle imediatamente. A interpolação visual conclui em seguida. |

O app roda com arquivos locais servidos pelo próprio Mac. A interface usa fontes do sistema. Não há descoberta de dispositivos, Home Assistant ou armazenamento remoto.

## Caminho para app nativo

1. Empacotar o build web, o JSON e os assets em um app macOS com **SwiftUI + WKWebView**. Começar com uma janela e os mesmos controles. Usar uma ponte local para mensagens do contrato v1. Testar a abertura do app sem iniciar Vite ou consultar a rede.
2. Quando houver persistência nativa, adicionar **App Intents** e **WidgetKit** para ações pequenas, como aplicar Dinner ou alternar o pendente. O app e o widget podem ler o estado compartilhado de um **App Group**. O widget não precisa hospedar a cena 3D.
3. Avaliar iOS como uma interface adaptada a toque reaproveitando o viewer e o contrato. Compartilhar uma cópia com a esposa e sincronizar estado entre aparelhos são decisões separadas. Um piloto pode transportar a composição por arquivo antes de escolher sincronização.

Nenhuma dessas etapas exige mudar o modelo da casa. A versão desta rodada continua no navegador local.
