# Cozinha refinada no Blender

## Revisão 01 integrada

A [cena aprovada](<../../assets/blender/reviews/cozinha/Cozinha - revisao 01.blend>) usa a implantação existente. O refinamento inclui carvalho de veios direcionais, cavas em bronze acetinado, quartzo mineral com laterais em cascata, eletrodomésticos detalhados e três banquetas em madeira e linho. A ilha continua com **1,40 × 2,50 m**, com abertura sob o tampo e recorte para a cuba. A área da piscina aparece sem árvores.

Confira os renders da [ilha](../../assets/blender/reviews/cozinha/01-ilha.png), da [marcenaria e dos eletrodomésticos](../../assets/blender/reviews/cozinha/02-marcenaria.png) e da [cuba](../../assets/blender/reviews/cozinha/03-cuba.png). No app local, abra **Kitchen → Walkthrough**. A iluminação por ambiente, a alternância Day/Night e o Echo Show usam os controles do app.

Depois de salvar uma alteração no arquivo aprovado, exporte as peças para o app com:

```sh
sh tools/kitchen/export-review.sh
```

O GLB contém 19 texturas incorporadas e 88.244 triângulos únicos, com compressão Meshopt e malhas reaproveitadas pelas três banquetas. O app usa a geometria paramétrica quando o GLB está indisponível ou a marcenaria de um projeto importado tem dimensões diferentes. Use [a versão paramétrica](http://127.0.0.1:5173/?kitchen=original) para comparar.

## Primeira coleção

O [arquivo Blender anterior](../../assets/blender/kitchen-fittings.blend) serviu de base à revisão. Para recriar a cena editável em outro arquivo:

```sh
"/Applications/Blender.app/Contents/MacOS/Blender" -b assets/blender/kitchen-fittings.blend \
  --python-exit-code 1 --python tools/kitchen/review_kitchen.py -- "/tmp/Cozinha - revisao 01.blend"
```

[Captura inicial](before.png) · [Primeira coleção](after.png) · [Vista geral anterior](overview.png)
