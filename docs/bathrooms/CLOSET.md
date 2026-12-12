# Closet da suíte

O closet usa o mesmo projeto Godot, a mesma planta em metros e o ambiente existente `bath`. A marcenaria foi acrescentada ao trecho norte que estava vazio; a porta de correr já existente foi conservada e passou a acompanhar o closet quando esse ambiente é isolado.

## O que existia e o que foi desenhado

A fonte histórica `7f52da2f8058088a1c78a056a194e92634ce25ea`, em `src/reference-scenes.ts`, define uma folha branca de correr, trilho e puxador. Ela **não contém armários dentro do closet**. `data/home_source.json` também contém as divisórias do closet, sem volumes de roupeiro. Portanto, as divisões, roupas, gavetas e sapateiras desta etapa são uma proposta nova, explicitamente registrada em `data/closet_assets.json`.

A nova composição tem quatro módulos de carvalho, fundos claros recuados, bordas arredondadas de marcenaria, três gavetas com frestas e puxadores metálicos independentes, dois trechos de cabideiro, prateleiras, roupas penduradas com mangas e pregas, peças dobradas, sapatos e caixas de tecido. As roupas incluem gola, bainha, costuras, botões e ganchos. São detalhes geométricos estáticos; não existe simulação de tecido ou abertura de gavetas nesta etapa.

As medidas de arquitetura, os móveis do quarto, seus identificadores, os pivôs e as posições salvas permanecem os mesmos. O acesso entre banho e closet pertence à implementação da arquitetura do banheiro, não ao gerador do closet.

Uma barra opalina discreta acompanha a parte inferior da prateleira superior, iluminando cabideiros e prateleiras centrais. Ela usa o ID estável `closet-north-strip` e participa do sistema de clique para ligar/desligar. Como o closet não tem janela, o modo automático mantém 55% dessa luz durante o dia; uma escolha explícita de **Desligado** apaga tanto a luz real quanto o brilho do difusor. O nível automático não cria uma preferência de usuário persistida.

## Implantação e circulação

Todas as coordenadas abaixo usam **X horizontal, Y altura e Z profundidade**, em metros, iguais às coordenadas mundiais do Godot.

| Elemento | Medidas e posição |
| --- | --- |
| Marcenaria norte | X de 0,30 a 3,32; largura de 3,02 m |
| Caixa dos armários | Z de 0,25 a 0,81; profundidade de 0,56 m |
| Puxadores das gavetas | Extremo real em Z = 0,833 m |
| Altura | Base em Y = 0,055 m; topo em Y = 2,48 m |
| Divisões verticais | X = 0,30; 1,08; 1,76; 2,48; 3,32 m |
| Circulação diante dos armários | Ao menos 0,755 m até a face norte da divisória, em Z = 1,59 m |
| Trecho leste reservado | X de 2,31 a 3,40; Z de 1,65 a 3,47 m; sem marcenaria nova |
| Entrada original pela suíte | Vão em X = 3,46; Z de 2,05 a 2,75 m; sem alteração pela nova marcenaria |

A folha de correr original tem centro em `(3,55; 1,19; 3,04)` e dimensões de `0,045 × 2,20 × 0,78 m`. Sua posição parcialmente aberta foi mantida integralmente, inclusive a sobreposição original de 10 cm junto ao retorno do vão. O projeto não passa a alegar uma medida de passagem maior do que a existente.

## Separação exata do contexto anterior

O arquivo imutável `assets/imported/primary-bedroom/fixed-master-source.glb` tem 3.932 triângulos. A preparação anterior do quarto havia substituído 300 triângulos da cabeceira e 12 do difusor, deixando `assets/bedrooms/master-context.glb` com 3.620 triângulos. Nenhum desses dois arquivos é escrito pelo gerador do closet.

| Saída | Triângulos | Conteúdo |
| --- | ---: | --- |
| `assets/bathrooms/closet-master-context.glb` | 3.296 | Penteadeira, prateleiras, espelho oval, vaso e plantas do quarto |
| `assets/bathrooms/closet-door-context.glb` | 324 | 300 da folha, 12 do trilho e 12 do puxador |
| Soma conservada | **3.620** | Cada triângulo anterior aparece exatamente uma vez |

A separação copia as posições, normais, UVs, cores de vértice e índices de material, sem recortar triângulos, remodelar a porta ou alterar os materiais anteriores. O gerador confirma a igualdade dos atributos por triângulo e testa a relação com a fonte imutável. O teste Godot repete essa verificação diretamente nos bytes dos GLBs, sem depender apenas dos números declarados no manifesto.

A substituição é encadeada: `fixed-master.glb` já era substituído por `master-context.glb`; o manifesto do closet substitui esse contexto pelo residual. Assim, o gerador anterior pode continuar produzindo seu arquivo original, e a integração usa uma única versão final do contexto no cenário.

O espelho oval da penteadeira continua no quarto, em X = 6,685, centro Y = 1,60 / Z = 2,01, com 0,54 m de largura e 1,60 m de altura. Seus dados estão em `retained_mirror`. As luzes `master-vanity-shelf-1`, `master-vanity-shelf-2` e `master-vanity-mirror` conservam suas identidades e passam a resolver o arquivo residual. Esta etapa não cria um espelho adicional no closet.

Na revisão global seguinte, a face original `Surface_5` passou a participar das reflexões planas compartilhadas. Seus 48 triângulos preservam a silhueta oval e todos os atributos importados; nenhum GLB ou material de origem foi alterado. O seletor explícito `mesh_name` evita aplicar o reflexo ao vaso e à folhagem, que também usam o nome histórico `LegacyPBR`. O espelho da penteadeira e os três espelhos dos banheiros disputam o mesmo buffer: somente a face útil escolhida recebe uma atualização, sem uma câmera adicional permanente. A luz da moldura continua independente, com o mesmo identificador salvo.

## Recursos e materiais

| Recurso | Triângulos | Superfícies | Tamanho do GLB |
| --- | ---: | ---: | ---: |
| Nova marcenaria, conteúdo e perfil de luz | 61.616 | 14 | 4.477.432 bytes |
| Porta de correr conservada | 324 | 1 | 46.308 bytes |
| Total atribuído ao closet | **61.940** | **15** | **4.523.740 bytes** |
| Limite adotado | Menos de 80.000 | Menos de 30 | — |

A madeira e os quatro acabamentos de roupa compartilham os mapas já existentes de carvalho e linho. Há seis imagens embutidas no GLB, correspondentes a albedo, normal e rugosidade de cada família. As rugosidades são armazenadas no canal verde do padrão glTF; os UVs usam medidas métricas. O importador gera mipmaps e níveis de detalhe de geometria. As partes com o mesmo material são agrupadas em uma única superfície: cada cabide, botão ou costura não acrescenta uma chamada de desenho independente.

A primeira captura revelou que o mapa de carvalho compartilhado era uma base neutra para colorização, e o fator branco deixava os armários com aspecto pintado. A revisão aplica o tom linear `(0,42; 0,27; 0,14)`, cinco repetições da textura por metro e intensidade de normal de 0,14. Isso aproxima os armários da madeira quente usada nos banheiros e reduz o desenho exagerado dos veios observado no primeiro render.

O novo difusor acrescenta uma superfície ao modelo; sua lente emissiva controlada em tempo de execução e uma `OmniLight3D` completam a iluminação. Essa luz tem alcance de 2,3 m, energia máxima de 0,40 e sombras desativadas. A posição da luz local privilegia as roupas e o centro da marcenaria; trata-se de uma aproximação econômica de uma faixa linear, não de uma simulação fotométrica de cada LED.

A física usa **35 caixas para a marcenaria** e **3 para a porta original**. Roupas, cabides, barras, alças, caixas de tecido e cadarços são detalhes visuais. Prateleiras, montantes e gavetas continuam sólidos; o vão sob os armários e a circulação não viram uma caixa única que atravessa o espaço vazio.

Os números acima representam recursos realmente gerados e importados. Não equivalem a uma medição de FPS em um Mac. A avaliação final de iluminação, materiais e desempenho no hardware do usuário continua separada da validação de importação e física.

## Regeneração e verificação

Na raiz do projeto, com Python, NumPy, Pillow e `meshoptimizer==0.2.30a0` disponíveis:

```bash
python3 tools/blender/build_closet.py
godot --headless --path . --editor --quit
godot --headless --path . --script res://tests/test_closet_assets.gd
```

O gerador usa `tools/blender/bath_geometry.py`, não executa Blender nem precisa acessar a rede. Ele é determinístico, conserva os hashes dos dois arquivos de origem e falha se a fonte ou o contexto anterior mudar sem revisão da seleção.

O teste específico verifica a conservação exata de atributos, a presença única dos três arquivos no mundo de produção, a classificação de ambientes, a resolução das luzes existentes, os limites reais da geometria, os materiais e mipmaps importados, as colisões dos montantes/gavetas/prateleiras e a ausência de colisões sobre as roupas e os trajetos de circulação. Também verifica o tom de madeira, o nível automático da barra, a precedência do comando de desligar e um clique por raycast real a partir do corredor. A validação da abertura entre banho e closet e dos demais ambientes fica nos testes de arquitetura e no conjunto completo `tools/validate-godot.sh`.

Verificação final desta revisão no Godot `4.7.2.stable.official.ed1daf0bf`: **57 verificações e zero falhas**, incluindo o tom de madeira, o nível automático de luz, o desligamento explícito e o clique físico sobre a barra. A preparação inicial também confirmou uma reconstrução determinística dos três GLBs, seus arquivos de importação e do manifesto, com os mesmos sete hashes. Esse registro confirma a integração técnica, sem substituir uma avaliação visual na GPU do Mac.
