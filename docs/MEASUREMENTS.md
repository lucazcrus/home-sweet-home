# Levantamento de referências — Casa de Indaiatuba

> **Contexto atual — Godot:** as seções de novembro abaixo registram decisões da versão original e citam arquivos React/Three.js preservados no histórico. Elas não afirmam que esses recursos já estejam todos ativos no app atual. A base foi integrada até `f285895`; a etapa de dezembro preserva as medidas e posições da casa e aplica os modelos revisados primeiro na sala. O estado funcional está em [`../STATUS.md`](../STATUS.md).

## O que as referências mostram

- **Planta baixa cotada:** retângulo cotado de 10 × 20 m na planta, sem implantação do lote confirmada; dormitórios laterais de 3,05 × 3,00 m; ilha de cozinha de 1,40 × 2,50 m; circulação indicada em 5,72 m; salas e áreas integradas com cotas de 5,00 m e 5,40 m. A planta não nomeia os ambientes e alguns trechos estão sem cotas suficientes para reconstruir cada parede com precisão.
- **Fotos da casa existente:** fachada térrea de volumes retos e cobertura plana; esquadrias escuras; grande pano de vidro na sala; cozinha integrada com ilha branca e face revestida em pedra; portas de correr para o pátio; piscina compacta, ducha e muro com pedra; porcelanato claro nas áreas sociais e piso amadeirado nos quartos/corredor; marcenaria clara com madeira.
- **Imagens de conceito:** indicam a direção de decoração pretendida, mas não servem para medir a arquitetura. As decisões anteriores do projeto pedem fachada mais clara, vidro frontal transparente, madeira na porta da garagem e revisão do deck/paisagismo da piscina.
- **Esboço do escritório:** organiza a marcenaria em um cômodo de aproximadamente 2,95 × 2,95 m. É referência de interiores; não substitui a planta arquitetônica.

## Graus de confiança

| Elemento | Confiança | Base |
|---|---|---|
| Retângulo cotado da planta 10 × 20 m | Alta | Cota explícita na planta |
| Dormitórios de 3,05 × 3,00 m | Alta | Cotas explícitas na planta |
| Ilha de 1,40 × 2,50 m | Alta | Cotas explícitas na planta e proporção nas fotos |
| Materiais e esquadrias principais | Alta | Fotos da casa existente |
| Nome e uso de todos os cômodos | Média/baixa | Planta sem nomes; fotos não cobrem todos os ângulos |
| Alturas, espessuras, vãos ocultos e posição exata de mobiliário fixo | Baixa | Sem cortes, elevações ou levantamento presencial |
| Piscina, pátio e paisagismo pretendido | Média | Fotos mostram a condição atual; mudanças desejadas estão em imagens e instruções anteriores |

## Leitura do modelo atual

O modelo partiu de um blockout e passou pelas revisões descritas abaixo: pátio/piscina abertos, esquadrias, coberturas em alas e decoração procedural. Paredes, usos dos ambientes, alturas e vãos sem cotas ainda envolvem interpretação. Não é uma transcrição executiva da planta.

## Próxima revisão geométrica

1. Traçar o perímetro e as paredes diretamente sobre a planta, mantendo a escala do retângulo cotado de 10 × 20 m.
2. Conferir a orientação frente/fundos e os vãos com as fotos de fachada, sala e portas de correr.
3. Modelar cozinha, painéis fixos, esquadrias, piscina e áreas externas como grupos independentes.
4. Aplicar acabamentos observados e, em camadas separadas, as mudanças de decoração já escolhidas.
5. Revisar as vistas superior, frontal e internas antes de preencher a casa com móveis soltos.

O modelo serve para estudo visual e decoração. As medidas sem cota devem permanecer identificadas como estimativas até conferência com a planta executiva ou medição no imóvel.


## Revisão da fachada pelas duas fotografias — 13/11/2026

A referência desta revisão é a fachada existente mostrada de frente e pelo canto: marquise baixa à esquerda, pergolado aberto junto ao muro, porta ripada, pano de vidro alto com perfis finos, pedra em tons cinza/ocre e duas palmeiras no jardim.

- Pórtico alto: topo aproximado em 5,12 m; largura visual de cerca de 3,90 m.
- Marquise da garagem: topo aproximado em 3,28 m, com profundidade de 5,10 m, forro rebaixado, juntas, spots e rufo escuro.
- Vidro frontal: painel aproximado de 2,30 × 3,50 m, dividido em três colunas e três faixas por perfis escuros. O material reflete um ambiente de céu gerado localmente.
- Entrada: 42 ripas individuais, frestas, puxador afastado, fechadura digital, rodapé e soleira.
- Revestimento pétreo: lâminas em relevo, alturas e comprimentos variados, oito tons e textura de relevo.
- Exteriores: placas de concreto lavado com juntas de grama, balizadores, bordadura, palmeiras com folíolos modelados e arbustos com folhas individuais.

As alturas e a projeção frontal do jardim são estimadas pelas fotografias. A extensão do acesso além do retângulo da planta é uma composição visual: não há levantamento do terreno que permita tratá-la como implantação medida. As cotas 10 × 20 m anteriormente chamadas de lote passam a ser identificadas como o retângulo cotado da planta.

O gerador mantém os principais volumes em JSON/Collada. Ripas, folíolos, pedras em relevo, perfis, ferragens e luminárias detalhadas são produzidos no navegador por `src/facade.ts`.


## Pátio e iluminação — revisão de 13/11/2026

A releitura visual da planta identifica o retângulo de **2,80 × 3,00 m como piscina**, dentro de um pátio de **5,40 × 5,72 m**. O antigo blockout ocupava esse espaço com a suíte e uma cobertura contínua; essa interpretação foi corrigida. A suíte passa à ala posterior e a cozinha abre para o pátio por uma esquadria de correr. As paredes da circulação e dos quartos foram reposicionadas para liberar o espaço externo. Pisos, base do terreno e coberturas agora contêm recortes geométricos reais; a piscina não é uma textura sobre um piso sólido.

Referências cruzadas: planta cotada e fotos reais **13, 26, 38, 39** (piscina/pátio), **01, 10, 11, 23–25, 36, 37** (conexão com a cozinha), **28 e 42** (aberturas e iluminação da ala íntima). As fotos 19–21, 31–33 e 44–46 mostram áreas comuns do condomínio e não foram incorporadas como dependências da casa.

- Piscina com banco submerso, revestimento em módulos verdes, borda com juntas, água animada com reflexão planar e cáusticas decorativas; profundidade e altura do banco estimadas.
- Ducha cromada em painel pétreo, ralo, esquadrias pretas com trilhos/puxadores, persiana, porta de serviço e canteiros com moréias, folhas tropicais e seixos vermelhos.
- O deck das fotos não foi reproduzido nesta revisão; manteve-se o piso claro para respeitar a orientação anterior de retirar o deck. A substituição final por pedras e grama continua a ser uma decisão de paisagismo.
- O pequeno recuo de 0,57 × 1,35 m junto à ala íntima também fica descoberto. Sua interpretação como jardim de luz é provisória, pois a planta não nomeia o recuo e as fotografias não confirmam sua posição com precisão.
- A alternância Dia/Noite passa a operar sem recriar a cena, preservando a câmera. Sol e luz difusa diminuem na transição; luar, arandelas, spots, balizadores e luzes subaquáticas assumem a iluminação. As luminárias emitem luz sobre a geometria, além do brilho visual das lentes.
- As sombras e reflexos servem ao estudo visual. Sem orientação solar georreferenciada, dados fotométricos ou cálculo de iluminação global, não constituem simulação luminotécnica.

A geometria compartilhada do pátio está em `src/architecture.json`; `npm run check:model` verifica as cotas, vazios nas coberturas e pisos, dimensões positivas e correspondência entre o modelo gerado e a cópia pública. As posições iniciais dos móveis afetados foram migradas apenas quando ainda correspondiam à composição original; móveis personalizados e posições editadas permanecem preservados.


## Otimização de desempenho — 13/11/2026

A renderização passou a usar `src/viewer.ts`, com contexto WebGL e cena persistentes. O agrupamento de superfícies em `src/optimize-scene.ts` preserva a geometria original e suas cores/UVs; a troca de visibilidade da cobertura, paredes e terreno opera em grupos independentes. O ajuste de posição conserva a geometria do móvel, e o redimensionamento substitui apenas a peça alterada.

O tratamento visual é progressivo: navegação com resolução adaptativa e FXAA, composição parada com SMAA e oclusão ambiente em cache. A luz difusa das luminárias fixas quentes é amostrada em um campo tridimensional pré-calculado (`src/light-volume.ts`), com restrições por setor para reduzir vazamentos entre pátio, garagem e interiores. A aproximação é exata no termo direcional para normais alinhadas aos eixos, e interpolada em superfícies curvas. Sol, luar, luminárias principais com sombras e refletores da piscina permanecem em tempo real. A água mantém ondulação e reflexos planares, atualizados a uma frequência menor que a navegação.

Os detalhes modelados da casa e a revisão do pátio permanecem preservados. O ganho medido e o procedimento de reprodução estão no LEIA-ME. Quatorze testes automatizados cobrem preservação geométrica, visibilidade independente, água/vidro/instâncias, reutilização da oclusão, Dia/Noite, iluminação estática e conservação de objetos/recursos durante a edição de móveis.


## Interiores e jardim de inverno — nova revisão de 13/11/2026

As imagens `Imagens Geradas/Escritorio.jpeg`, `Fachada.jpg`, `Quarto Master.jpeg` e `Sala.jpg` foram interpretadas como propostas de decoração, sem utilizar as imagens como planos dentro da cena. Marcenaria, estofados, mesas, monitores, espelho, luminárias, livros e vegetação são geometria 3D local. A fachada atual substitui as lâminas escuras por pedra clara irregular e remove a subdivisão do vidro, seguindo o conceito gerado. Os SUVs preto e azul são modelos procedurais aproximados, sem fidelidade de produto.

A nova fotografia confirma um jardim de inverno, com porta de correr envidraçada voltada ao corredor, árvore, canteiro elevado, seixos vermelhos e parede revestida. Conforme a indicação do proprietário, o escritório fica na ala posterior, com o jardim entre ele e hóspedes. O antigo recuo foi ampliado para **1,30 × 1,65 m**, estimados por fotografia; esse valor substitui a interpretação provisória de 0,57 × 1,35 m registrada acima e deve ser medido. Pisos, lajes e forros têm recorte no vazio, que permanece a céu aberto.

O seletor de ambientes recorta as geometrias já agrupadas por quatro planos reutilizáveis, incluindo sombras e normais da oclusão. Os forros de gesso acompanham as alas cobertas; a detecção da posição da câmera ativa teto e paredes completas em interiores. O arraste de mobiliário foi removido. A edição por coordenadas permanece no inspetor. A migração de decoração tem versão própria: substitui os móveis iniciais conhecidos uma vez e mantém peças personalizadas.


## Correção por anotações e fotografias da cozinha — 13/11/2026

O pedido atual corrige as janelas do escritório e de hóspedes para as faces do jardim de inverno; fecha em alvenaria branca a antiga janela inferida na circulação voltada ao pátio; e restitui o deck de madeira, agora solicitado expressamente. A esquadria do jardim de inverno permanece de vidro. A foto da sala confirma a estante/buffet na parede posterior do jantar, com passagem à esquerda, e não na mesma parede do sofá. Essa parede foi modelada e a composição reposicionada.

Na cozinha, as fotografias mostram bancada em madeira com portas claras superiores e nichos espelhados, cuba e torneira altas, churrasqueira junto ao pátio, torre de forno/micro-ondas, geladeira, ilha com cooktop e coifa, pedra na face para o jantar e LED no forro. Esses elementos substituem o detalhamento genérico anterior. A cuba tem um vazio real no tampo; a água e os vazios do pátio continuam preservados.

O esboço do escritório informa bancada de 2,15 m por 0,70 m; essas dimensões foram usadas no tampo principal. O retorno foi organizado com aproximadamente 0,875 m além da profundidade do tampo. A identificação das paredes e a posição das aberturas seguem a orientação do proprietário. O jardim mantém o vão estimado da revisão anterior; a dimensão não foi promovida a cota medida.

## Ampliação do escritório e identificação dos carros — 14/11/2026

O proprietário confirmou que o escritório estava pequeno e que a marcenaria verde oculta uma porta para o lavabo. A largura livre foi ampliada para **2,92 m** e a profundidade livre máxima para **2,95 m**, aproximando o esboço de 2,92 × 2,95 m. O recuo junto ao jardim de inverno foi preservado: o cômodo não é um retângulo livre completo. A parede norte agora possui vão real, verga e folha de 75 cm; o lavabo foi detalhado como WC, sem chuveiro. Ao abrir a porta, o isolamento reúne os dois ambientes para mostrar a conexão. As cotas da porta, alturas e módulos da estante são estimativas de modelagem, aguardando medição.

As novas fotos identificam os carros como **Tiggo 5x Turbo 2022 preto**, com a frente anterior ao Pro, e **Volvo EX30 azul**. Elas substituem o conceito genérico de SUVs da revisão anterior. Os modelos próprios usam carrocerias curvas, aberturas de roda, vidros inclinados e detalhes específicos de grade, iluminação e rodas. As dimensões comerciais orientam a escala; a forma foi aproximada pelas fotografias, sem modelo digital oficial. O LEIA-ME registra as fontes dimensionais e os controles da porta.

## Correção pelas 13 anotações — 15/11/2026

As anotações 9–11 corrigem a interpretação anterior: o ambiente intermediário inteiro é jardim de inverno; o cômodo chamado “adicional” corresponde ao quarto de hóspedes. A revisão preserva somente escritório, jardim e hóspedes nessa sequência. A planta original mostra janelas opostas para a área central, coerentes com essa leitura. O vazio passa a ocupar a largura da ala lateral e todas as camadas de piso/forro/cobertura são recortadas. A extensão modelada de 3,05 × 3,23 m segue os alinhamentos atuais; não é uma nova medição executiva. As cotas da planta e o levantamento físico continuam prevalecendo para obra.

A janela de cada quarto foi centralizada para o jardim e a cama de hóspedes foi girada, com a cabeceira para essa parede. A anotação 12 fecha o acesso do lavabo frontal para a circulação e abre uma passagem exclusiva pelo quarto de hóspedes. A anotação 5 conserva o lavabo posterior acessível pela porta oculta do escritório; os dois acessos pertencem a lavabos distintos.

O pedido da ilha vazada substitui a face revestida das fotografias anteriores. O tampo mantém 1,40 × 2,50 m; a caixa recuada deixa 56 cm para as pernas e três banquetas com estofado verde musgo. A checagem geométrica dos móveis e módulos identifica sobreposições indevidas e mantém os contatos intencionais de montagem. A migração preserva a decoração personalizada salva pelo proprietário.
