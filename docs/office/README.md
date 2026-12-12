# Escritório refinado no Blender

## Revisão 01 integrada

O [escritório editável](<../../assets/blender/reviews/escritorio/Escritorio - revisao 01.blend>) mantém o tampo contínuo em L de **1,575 × 2,15 m**, os dois postos, as cadeiras e o acesso ao lavabo. O carvalho e a laca sálvia têm materiais próprios. As cadeiras têm trama aberta no encosto, apoio lombar, costura e rodízios duplos. Os periféricos, os nichos e a folha frisada da porta têm peças separadas para edição.

As três câmeras mostram a [entrada](../../assets/blender/reviews/escritorio/01-escritorio.png), os [postos de trabalho](../../assets/blender/reviews/escritorio/02-estacoes.png) e a [porta oculta aberta](../../assets/blender/reviews/escritorio/03-porta-oculta.png). A cena salva abre com a porta fechada. A folha usa o pivô original e abre rumo ao lavabo com um giro de **84,6°** sobre Z no Blender. O GLB mantém o pivô e a navegação do app.

## Escritório disponível no app local

Abra o [app local](http://127.0.0.1:5173/) e selecione **Office → Walkthrough**. Use **Office → 3D** para ver as duas estações e a marcenaria juntas. A opção **Open hidden door** continua acionando a porta para o lavabo.

O app substitui a bancada, as cadeiras, o tapete, as estantes, seus objetos, o batente e a folha da porta. A luz das prateleiras responde a Day/Night. O Echo Dot continua no ponto existente com os controles do app.

Mover ou girar um móvel no editor conserva a geometria do Blender. Mudar dimensões, material ou nome usa a geometria paramétrica. O app também usa essa versão se o GLB falhar.

Depois de salvar uma alteração na cena de revisão, exporte os oito grupos para o app:

```sh
sh tools/office/export-review.sh
```

As malhas usam compressão Meshopt e as texturas estão incorporadas ao GLB. A cena de revisão mantém as próprias câmeras, o contexto do jardim e a iluminação de estúdio.

O [arquivo Blender anterior](../../assets/blender/office.blend) e as [capturas da primeira coleção](after.png) servem de comparação. No navegador, `?office=original` abre a [geometria paramétrica](http://127.0.0.1:5173/?office=original).
