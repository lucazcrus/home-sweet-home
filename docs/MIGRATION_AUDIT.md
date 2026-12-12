# Home — conciliação entre a versão local e Godot

Este é um **único projeto ativo**, com `project.godot` na raiz. A versão web
original permanece no histórico Git, no commit `7f52da2f8058088a1c78a056a194e92634ce25ea`, e não é uma segunda
aplicação instalada. A base Godot foi incorporada a partir de `3d79e0a7c6b198a3c4054b61a9e0017d2f314311`.

## O que foi preservado

- Código web original e funcionalidades mais recentes: recuperáveis pelo commit
  `7f52da2f8058088a1c78a056a194e92634ce25ea` e pela branch de backup local; **ainda não são funcionalidades
  portadas** para Godot.
- Fontes Blender `.blend` e imagens de revisão: `assets/blender/`.
- Exportações originais GLB/áudio/imagens: `assets/imported/`.
- Documentação e scripts de geração: `docs/` e `tools/`.
- Dados de layout salvos pelo app macOS: não são alterados pela migração.
- Códigos Swift anteriores: preservados em `tools/macos/` quando existirem,
  mas não são incorporados automaticamente ao aplicativo Godot.

## Modelos prontos para avaliação, não substituídos às cegas

**IMPORTANTE:** copiar um GLB não significa que a escala, posição, materiais,
colisões ou animações foram verificados na engine. Os modelos importados são
preservados e passam a estar disponíveis para a próxima etapa de comparação.
Não se sobrepõem automaticamente à cena ativa para evitar duplicação da casa.

| Original | Local Godot | Tamanho (bytes) |
|---|---|---:|
| `public/garage/tiggo-front.glb` | `res://assets/imported/garage/tiggo-front.glb` | 661,292 |
| `public/garage/tiggo.glb` | `res://assets/imported/garage/tiggo.glb` | 2,458,256 |
| `public/garage/volvo-front.glb` | `res://assets/imported/garage/volvo-front.glb` | 455,484 |
| `public/garage/volvo.glb` | `res://assets/imported/garage/volvo.glb` | 2,089,516 |
| `public/guest-bedroom/furnishings.glb` | `res://assets/imported/guest-bedroom/furnishings.glb` | 2,862,400 |
| `public/kitchen/fittings.glb` | `res://assets/imported/kitchen/fittings.glb` | 3,529,020 |
| `public/living/furniture.glb` | `res://assets/imported/living/furniture.glb` | 13,937,916 |
| `public/media/audio/kitchen.wav` | `res://assets/imported/media/audio/kitchen.wav` | 99,824 |
| `public/media/audio/living.wav` | `res://assets/imported/media/audio/living.wav` | 95,366 |
| `public/media/audio/office.wav` | `res://assets/imported/media/audio/office.wav` | 107,048 |
| `public/media/audio/tv.wav` | `res://assets/imported/media/audio/tv.wav` | 829,484 |
| `public/media/devices.glb` | `res://assets/imported/media/devices.glb` | 491,620 |
| `public/office/office.glb` | `res://assets/imported/office/office.glb` | 8,230,020 |
| `public/pilot/living-coffee.glb` | `res://assets/imported/pilot/living-coffee.glb` | 498,512 |
| `public/primary-bedroom/furnishings.glb` | `res://assets/imported/primary-bedroom/furnishings.glb` | 10,501,948 |
| `public/winter-garden/garden.glb` | `res://assets/imported/winter-garden/garden.glb` | 7,814,084 |

## O que precisa de portabilidade funcional

- Comparar o layout/UI da versão React/Swift com os controles nativos Godot.
- Corrigir zoom, gesto no trackpad e entrada/caminhada usando teste no macOS.
- Revisar a luz (exposição, materiais e HDR) com fotos do app real.
- Importar modelos prioritários da sala e validar `transform`, LOD e texturas.
- Portar, se ainda fizerem sentido, os recursos web de mídia, Spotify, tempo,
  iluminação, materiais e recursos de simulação. **Nenhum deles é considerado
  implementado somente por preservar os arquivos.**

Total de arquivos antigos preservados no mesmo caminho: 147.
Total de assets convertidos para `res://assets/imported/`: 16.
