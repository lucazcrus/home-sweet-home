# Banheiro da suíte

O banheiro da suíte passa a usar quatro conjuntos modelados em metros, importados
pelo mesmo projeto Godot: bancada, box, vaso e espelho. A substituição remove os
dois blocos originais de bancada/box por correspondência exata de nome, grupo,
posição e dimensões. Os volumes antigos não ficam sobrepostos aos novos.

## Origem das medidas e decisões de projeto

A fonte continua sendo `data/home_source.json`, migrada do commit
`7f52da2f8058088a1c78a056a194e92634ce25ea`. A conferência do
`gerar-modelo.mjs` original encontrou somente a bancada e o box; não havia vaso,
espelho ou marcenaria detalhada desse banheiro. Portanto, os acabamentos e os
equipamentos acrescentados são propostas de modelagem, não medidas levantadas
da casa real.

As coordenadas abaixo já estão no sistema do Godot: X/Y/Z, com Y vertical.

| Elemento | Medida de origem preservada | Detalhamento acrescentado |
| --- | --- | --- |
| Bancada | Centro `(1.70, 0.48, 3.15)`, volume nominal `0.80 × 0.90 × 0.48 m` | Carvalho, frentes de gaveta com folga, puxadores, tampo recortado, cuba rebaixada, misturador curvo e acessórios contidos no tampo |
| Box | Centro `(0.70, 0.95, 2.15)`, projeção `0.85 × 0.80 m`, vidro até aproximadamente `1.90 m` | Vidro de 6 mm, ferragens, porta em posição aberta, bandeja rasa, ralo linear, ducha e chuveiro |
| Vaso | Não existia na fonte | Proposta compacta suspensa na parede norte: projeção `0.56 m`, largura `0.375 m`, assento e cuba realmente vazados |
| Espelho | Não existia na fonte | Superfície `0.70 × 0.98 m`, cantos arredondados, moldura fina e barra de luz quente |

O envelope do banheiro permanece entre X `0.15–2.25` e Z `1.65–3.55`.
As paredes têm espessura: as faces internas úteis são aproximadamente X
`0.24–2.19` e Z `1.71–3.47`. O vaso proposto deixa aproximadamente `0.61 m`
entre sua frente e a bancada. O acesso pelo closet é tratado separadamente em
`data/bathroom_architecture.json`; não é produzido pelo gerador dos móveis.

O piso original tem cota superior Y `0.055 m`. O gerador não cria outro piso nem
outras paredes. A peça sob o chuveiro é a bandeja do próprio equipamento, com
30 mm de espessura. O acabamento de porcelanato e a soleira do ambiente são
responsabilidade da integração arquitetônica. A marcenaria acompanha a projeção
original; seu rodapé é recuado, em vez de preencher todo o bloco de origem.

A coluna do chuveiro sobe acima da altura do vidro: a face inferior da ducha fica
em cerca de `2.13 m`, e o braço alcança `2.21 m`. Essas alturas são uma decisão
ergonômica de modelagem, explicitamente separada da caixa original de `1.90 m`.

## Geometria, acabamento e limites

O tampo usa um anel de pedra com abertura. A cuba é formada por seções sucessivas
até o fundo e a válvula; ela não é uma concavidade pintada sobre uma caixa sólida.
O vaso tem parede externa, borda, interior da bacia e assento oval vazado. A tampa
fica levantada para que o interior possa ser visto.

O misturador é um tubo curvado com aerador e comando lateral. O chuveiro tem
coluna, braço curvo, disco com bicos, misturador e ducha manual com mangueira
curvada. Os painéis do box têm espessura pequena e material transparente, em vez
de um volume de vidro ocupando o ambiente inteiro.

As cores não substituem os mapas. Carvalho, pedra e tecido usam os PNG existentes
em `assets/materials`, com UVs métricas, normal e rugosidade. Como a imagem do
carvalho é uma base clara para receber cor, o material usa um fator linear
marrom quente; a primeira revisão visual corrigiu a aparência branca da base.
O desenho de veio repete cinco vezes por metro e usa intensidade de normal
reduzida. Os metais e a porcelana usam os seus parâmetros PBR próprios.

`bath_geometry.py` reúne componentes que usam o mesmo material numa superfície
comum. Materiais e imagens não utilizados são removidos da exportação. As
texturas são incorporadas ao GLB, e o importador comum gera seus mipmaps. Não há
download em tempo de execução, dependência de Blender para regeneração ou
compressão de malha que exija decoder adicional.

| Arquivo | Triângulos | Superfícies | Tamanho em bytes |
| --- | ---: | ---: | ---: |
| `primary-vanity.glb` | 13.524 | 8 | 3.253.740 |
| `primary-shower.glb` | 12.948 | 7 | 785.760 |
| `primary-toilet.glb` | 4.584 | 5 | 146.952 |
| `primary-mirror.glb` | 2.124 | 4 | 71.880 |
| **Total** | **33.180** | **24** | **4.258.332** |

O orçamento desta etapa é inferior a 80 mil triângulos e 30 superfícies para o
banheiro completo. Esse orçamento descreve recursos; ele não é uma afirmação de
FPS medido no Mac. A qualidade e o custo do espelho dependem também do sistema de
reflexão da aplicação.

## Colisão e aberturas verificáveis

O manifesto descreve colisores por componente. Cada caixa inclui centro,
dimensões e quaternion, em metros. Não se usa o AABB completo do box ou da
bancada como obstáculo.

Os três colisores de vidro têm `optical_transparent: true` para os raios de visão/reflexo; continuam sólidos para a física, enquanto a bandeja mantém essa propriedade desativada.

| Verificação física | Resultado esperado |
| --- | --- |
| Raio vertical em `(1.70, *, 3.125)` | Entra pela cuba e só encontra seu fundo entre Y `0.77–0.80`; não colide no tampo a Y `0.93` |
| Raio vertical em `(1.73, *, 2.03)` | Atravessa a abertura do assento e chega ao colisor inferior entre Y `0.30–0.325` |
| Raio a Y `1.0`, X `0.83`, Z `2.75 → 1.95` | Passa pela entrada aberta do box |
| Raio lateral de X `0.95 → 1.30`, Y `1.2`, Z `2.30` | Encontra o vidro lateral, que continua sendo obstáculo físico |
| Cápsula de `0.44 m` de diâmetro e `1.65 m` de altura | Cabe no percurso reto pela abertura do box |

A folha do box está **modelada aberta a 90°**, com vão livre de aproximadamente
`0.566 m`. Esta etapa não implementa uma porta animada de chuveiro, torneira que
derrama água, descarga ou gavetas que abrem. As caixas de colisão respeitam os
vazios úteis, sem tentar representar cada bico ou parafuso com física de malha.

## Espelho e iluminação

A face reflexiva tem o material exclusivo `primary_mirror_face`, é plana em
Z `3.442` e aponta para `(0, 0, -1)`. Moldura, suporte traseiro e luz usam
materiais separados. O manifesto fornece centro, normal, tamanho e direção
vertical para o refletor da aplicação. A luz usa o identificador persistente
`primary-bath-mirror`; desligá-la deve remover tanto a iluminação quanto o
brilho da faixa opalina.

## Regeneração e validação

```bash
python3 tools/blender/build_primary_bath.py
godot --headless --path . --editor --quit
godot --headless --path . --script res://tests/test_primary_bath_assets.gd -- --no-save --no-restore
```

O gerador precisa de NumPy e Pillow. Ele escreve os quatro GLBs, configurações de
importação e `data/primary_bath_assets.json`. Não depende de checkout antigo, pois
as duas medidas de origem já estão no `home_source.json` atual. A geração possui
checagens de envelope, orçamento, abertura da cuba/vaso e percurso do box.

A suíte específica executou **71 verificações, sem falhas**, com o Godot
`4.7.2.stable.official.ed1daf0bf`. Ela importa a cena de produção, mede triângulos e
superfícies reais, verifica os mipmaps e normais, testa os raios e a cápsula no
servidor de física, confere a ausência dos blocos antigos, a face dedicada do
espelho, a luz e a seleção de ambientes. A inspeção visual em Forward+ feita
nesta etapa usa renderização de software; ainda não equivale a validação de
qualidade ou desempenho na GPU nativa do Mac do usuário.

O manifesto também contém câmeras de revisão para o conjunto, a cuba e o
chuveiro. A abertura da divisória, a apresentação do piso e a reflexão do espelho
têm testes de integração separados, pois pertencem à cena completa.
