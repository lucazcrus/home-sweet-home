# Carros da garagem
## Revisão com fotos reais

A versão atual usa como referência o **Tiggo 5x TXS 1.5 Turbo DCT preto, ano-modelo 2022**, e o **Volvo EX30 Cloud Blue**. A escolha do TXS segue o teto panorâmico, a frente e o acabamento do carro já representado. O Tiggo Pro de 2022 aparece em catálogos separados e tem uma frente diferente.

| Carro | Antes da revisão | Com as fotos |
| --- | --- | --- |
| Tiggo | [Frente, perfil e traseira](photos/tiggo-previous.png) | [Frente, perfil e traseira](photos/tiggo-complete.png) |
| EX30 | [Frente, perfil e traseira](photos/volvo-previous.png) | [Frente, perfil e traseira](photos/volvo-complete.png) |

- **Tiggo.** O capô baixa na ponta, a tampa traseira recebeu a faixa cromada entre as lanternas e o para-choque tem o aplique prateado largo e os refletores sobre as molduras ovais. A escala usa as medidas publicadas de 4,338 × 1,830 × 1,645 m, com 2,630 m entre eixos. [Fotos do Tiggo TXS](https://autobusiness.com.br/veiculo/caoa-chery-tiggo-5x--txs-2021-2022/21748) · [Ficha T/TXS](https://www.motoragora.com.br/caoa-chery-tiggo-5x-2022/)
- **EX30.** A calibração do perfil usa o entre-eixos de 2,650 m. Redesenhei o recorte menor da janela traseira, a cunha pintada da coluna, o vigia, o vinco das portas, o contorno escuro das lanternas e a placa no para-choque. Usei o azul-claro Cloud Blue das fotos. [Fotos do EX30](https://www.autobedrijfrutten.nl/52945877-volvo-ex30-single-motor-extended-range-plus-europa-69-kwh) · [Cotas oficiais](https://www.volvocars.com/en-ca/support/car/ex30/24w17/article/47d2c97fd33effd3c0a8cc3718c999b7-cf578f17ce837790c0a8b04a1abf9aaa-8664b2fa77a7e089c0a8296870d1a409/47d2c97fd33effd3c0a8cc3718c999b7-350655bc554de2a7c0a8b097561c9a50-8664b2fa77a7e089c0a8296870d1a409/0ed816eed33d98cac0a8cc377bc12bc7-e6a7973b2bf222b2c0a8b09757c97ec8-8664b2fa77a7e089c0a8296870d1a409/)

Em [garage-cars.blend](../../assets/blender/garage-cars.blend), habilite **Real photos · enable in Outliner** pela coluna **Disable in Viewports** (ícone de monitor, no filtro do Outliner). A imagem lateral do EX30 está posicionada usando os centros das rodas. Os outros ângulos ficam numa faixa atrás dos carros para consulta visual. As imagens ficam na pasta local `Projeto 3D/Fotos 3D/Referencias Automotivas` e são vinculadas ao Blender por caminho. Os GLBs contêm apenas as malhas e materiais. Fotos de perspectiva dão referências de forma, com precisão limitada para medir profundidade.

## Primeira versão dos modelos completos

A versão padrão carrega dois carros inteiros modelados no Blender nas vistas **Garage**, **Facade** e **Front**. Selecione **Garage → Walkthrough** para comparar na vaga ou use **Garage → 3D** para orbitar. A câmera e as dimensões do ambiente continuam as mesmas.

| Modelo | Versão com as frentes anteriores | Carro completo |
| --- | --- | --- |
| Tiggo 5x Turbo 2022 | [Frente, perfil e traseira](complete/tiggo-fronts.png) | [Frente, perfil e traseira](complete/tiggo-complete.png) |
| Volvo EX30 | [Frente, perfil e traseira](complete/volvo-fronts.png) | [Frente, perfil e traseira](complete/volvo-complete.png) |

[Captura dos dois na garagem](complete/garage-final.png).

As carrocerias usam superfícies abauladas com arcos de roda abertos, frisos finos, vãos de porta e para-choques com cantos arredondados. O Tiggo tem rodas de raios duplos e lanternas que envolvem as quinas. O EX30 tem rodas de desenho aerodinâmico e lanternas que acompanham os pilares, com segmentos em C abaixo. Os pneus têm flanco, banda e sulcos modelados. As rodas têm barril, raios, disco, pinça e cubo separados. A cabine, os vidros e os elementos reaproveitados da frente foram integrados aos dois modelos, com ajustes de material e encaixe.

Os modelos usam as dimensões e referências locais do projeto e são aproximações visuais. O comprimento total varia até cerca de 5 cm em relação à versão anterior devido à geometria do para-choque e lanternas. O centro das vagas, a bitola e a largura geral foram preservados. Os GLBs usam Meshopt, decodificado localmente pelo Three.js. Se um modelo completo falhar, o app tenta usar a frente Blender da rodada anterior e mantém a representação procedural como última alternativa.

### Editar os carros completos

Abra [garage-cars.blend](../../assets/blender/garage-cars.blend). Cada carro está em sua própria coleção com peças e materiais editáveis. Depois de salvar, rode:

```sh
sh tools/garage/build-cars.sh --from-blend
```

Para que a exportação preserve as origens, mantenha os nomes das coleções e seus deslocamentos laterais de apresentação. O comando sem argumentos regenera os carros a partir das medidas do projeto e de `garage-fronts.blend`. A reexportação a partir do arquivo editável foi conferida em Blender 5.3.1. Os limites ficaram dentro de 2 mm dos publicados e a contagem de triângulos coincidiu.

### Validação na garagem

Uma órbita de 8 s por versão em **Garage → Walkthrough**, no Dia/Chromium 158 em um Apple M1 Pro, na viewport de 1440 × 900.

| Métrica | Só as frentes Blender | Carros completos |
| --- | ---: | ---: |
| FPS | 60,0 | 60,0 |
| p95 de intervalo entre quadros | 16,7 ms | 16,8 ms |
| Tempo de CPU do compositor | 1,7 ms | 1,5 ms |
| Chamadas de desenho por quadro | 135 | 129 |
| Triângulos por quadro, arredondados | 558 mil | 438 mil |

Nenhuma das versões registrou desenhos durante 1,5 s em repouso. Verifiquei o carregamento na entrada da garagem e os dois níveis de recuperação com arquivos GLB bloqueados. O build, a checagem do modelo e os 51 testes passaram.

## Etapa anterior · frentes

Na cena do Home Sweet Home, selecione **Garage** em **Isolate room**, depois **Walkthrough**. Use [a versão com apenas as frentes Blender](http://127.0.0.1:5173/?cars=fronts) ou [a comparação com as peças originais](http://127.0.0.1:5173/?cars=original). A nova frente também carrega nas vistas **Front** e **Facade**. Uma frente pode voltar ao modelo procedural se o próprio GLB falhar.

[Antes](before.png) · [Depois](after.png)

| Modelo | Trabalho no Blender | Triângulos das peças substituídas | GLB |
| --- | --- | ---: | ---: |
| Tiggo 5x Turbo 2022 | Contorno cromado acetinado, grade rebaixada com insertos em relevo, entrada inferior e aletas | 35.536 → 16.100 | 661.292 B |
| Volvo EX30 | Faróis em martelo com carcaça, suportes e emissores separados, luzes verticais e aletas curvas da entrada inferior | 15.464 → 11.888 | 455.484 B |

Os testes comparam os limites externos de cada carro após a troca e verificam os atributos da malha. A integração mantém rodas, vidros, cabine, pintura da carroceria, emblemas e posições no estacionamento. As novas peças usam materiais PBR e são agrupadas por material na exportação. O trabalho usa as dimensões do projeto e a referência local da garagem.

## Editar e exportar no Mac

Abra [garage-fronts.blend](../../assets/blender/garage-fronts.blend). As duas coleções `new fascia` têm as peças editáveis. As coleções `reference` mostram a geometria existente como guia de encaixe. As duas montagens ficam separadas no viewport. Preserve os nomes das coleções e a posição dos carros-guia para que a publicação mantenha a origem local.

Depois de salvar o arquivo no Blender, rode:

```sh
sh tools/garage/build.sh --from-blend
```

O comando exporta os dois GLBs e respeita o arquivo Blender salvo. Rodar `sh tools/garage/build.sh` sem argumentos recria essas peças e o arquivo Blender a partir do Python e das medidas do app. Use essa forma somente quando quiser regerar a fonte. O fluxo foi verificado com Blender 5.3.1, sem baixar modelos externos.

## Teste na garagem

Uma órbita de 8 s por versão, usando **Garage → Walkthrough** no Dia/Chromium, em Apple M1 Pro. Viewport de 1440 × 900.

| Métrica | Original | Blender |
| --- | ---: | ---: |
| FPS | 60,0 | 59,9 |
| p95 do intervalo entre quadros | 16,7 ms | 16,7 ms |
| CPU do compositor | 1,3 ms | 1,2 ms |
| Chamadas de desenho por quadro | 122 | 119 |
| Triângulos por quadro, arredondados | 582 mil | 558 mil |

Não houve chamadas de desenho com a vista parada durante a janela observada de 1,25 s nas duas versões. O teste também bloqueou o GLB do Tiggo e confirmou que o EX30 continuou usando a versão Blender. O build, as verificações do modelo e os 49 testes passaram.
