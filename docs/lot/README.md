# Sala mobiliada e terreno

Abra o [app local](http://127.0.0.1:5173/), que carrega a coleção de móveis do Blender por padrão. Em **Living and dining → Walkthrough**, compare **Day** e **Dinner**. **Garage** e os outros cômodos continuam acessíveis pelo mesmo seletor.

## Sala de estar e jantar

A [cena aprovada no Blender](<../../assets/blender/reviews/sala/Sala - revisao 01.blend>) é a origem dos 11 modelos usados no app. A coleção inclui sofá, poltronas, mesas de centro e lateral, tapete, abajur, mesa e cadeiras de jantar, rack, buffet e pendente. Os modelos da poltrona e da cadeira são reutilizados nas posições existentes. As texturas PBR reproduzem os veios do carvalho, o relevo do couro e as tramas do linho e da lã. A palhinha das portas e a fibra do pendente têm vãos modelados. As seções mais finas da trama foram simplificadas para a versão interativa.

O app mantém os IDs e os posicionamentos dos móveis, assim como a seleção no editor. Alterar o nome, o material ou as dimensões de um móvel usa a geração paramétrica. Um rack personalizado em um projeto importado conserva sua geometria. Se o GLB faltar ou estiver incompleto, o app usa os móveis paramétricos. As luzes continuam no Three.js, inclusive o controle do pendente no jantar. O GLB contém os móveis e suas texturas. O cenário, as câmeras e as luzes de estúdio da revisão ficam no Blender.

Para reexportar a revisão salva no Blender, rode:

```sh
sh tools/living-room/export-review.sh
```

O comando preserva a cena editável e grava `public/living/furniture.glb` com texturas embutidas e malhas comprimidas com Meshopt. O GLB da revisão tem 15,27 MiB e 332.452 triângulos. Com as poltronas e cadeiras repetidas, os móveis somam 427.728 triângulos na sala. Os modos de comparação local abrem os [móveis paramétricos](http://127.0.0.1:5173/?living=original) e o [primeiro piloto da mesa](http://127.0.0.1:5173/?living=pilot).

## Terreno

A vista **3D** da casa inteira passa a enquadrar o lote. **Roof** revela a cobertura e **Site** alterna a apresentação do terreno. A base finita com gramado nas laterais, calçada contínua, guia, arbustos, árvores e cerca mede aproximadamente **14,7 × 29,5 m**. Essas são dimensões de apresentação, escolhidas para emoldurar a casa. Os portões aparecem abertos junto aos acessos de carro e pedestre. A arquitetura existente e o vazio da piscina foram preservados.

O terreno fica oculto quando um cômodo é isolado. A cerca e a vegetação usam malhas instanciadas. As superfícies estáticas reutilizam a luz, as sombras, os materiais e o render sob demanda do app. Use [a versão anterior do entorno](http://127.0.0.1:5173/?lot=original) para comparar.

## Capturas e verificações

- Sala de estar e jantar na primeira coleção: [antes](furniture-before.png), [Day](furniture-day.png) e [Dinner](furniture-dinner.png).
- Vista geral da casa: [antes](lot-before.png) e [com o terreno](lot-after.png).

Na integração da revisão, o build para macOS, a verificação do modelo, os 70 testes do app e as 9 verificações de layout passaram. A sala revisada foi conferida em Walkthrough no app do Mac, incluindo o controle do pendente e o retorno à visão geral com Esc.
