# Home — estado do projeto

Atualizado em 12 de dezembro de 2026. **Fonte atual: 0.8.0.** Um único projeto Godot na raiz do repositório, para uso pessoal nos Macs de Lucas e Fernanda. iPad e iPhone continuam adiados.

## Base e organização

O trabalho avançado do Mac foi preservado em `7f52da2` e integrado ao Godot. Nesta rodada, o GitHub `main` foi conferido em **`742385bf5b2ec81d545099795e9ac049aef2cabb`**, correspondente à etapa 0.7. A reconciliação antiga terminou; a integração 0.8 ainda precisa ser publicada.

O projeto editável continua em `project.godot`, neste repositório. O ZIP do aplicativo contém o executável e o instalador. O pacote incremental de código serve para atualizar a mesma pasta existente. Modelos e estudos originais permanecem como fontes de autoria; não existe outro runtime ativo.

**Ordem de trabalho definida por Lucas:** fazer os outros ambientes antes da revisão dele no Mac. Essa revisão não bloqueia a integração dos cômodos; as verificações internas de geometria, física e comportamento continuam durante o trabalho.

## Modelos dos demais ambientes integrados

| Ambiente | Trabalho realizado | Orçamento do conjunto |
| --- | --- | --- |
| Cozinha | Marcenaria em carvalho, pedra, eletrodomésticos, cuba e três banquetas do modelo revisado; recorte da cuba e vão da ilha preservados | 113.116 triângulos / 42 superfícies |
| Quarto principal | Cama e enxoval, dois criados, dois abajures e cabeceira revisados; tapete, banqueta e contexto existentes preservados | 235.528 triângulos / 47 superfícies |
| Quarto de hóspedes | Cama, roupa de cama e criado revisados nas posições originais | 61.472 triângulos / 12 superfícies |
| Escritório | Mesa dupla, cadeiras, tapete, estantes e decoração revisados; porta oculta preserva pivô e animação | 207.720 triângulos / 68 superfícies |
| Jardim de inverno | Vegetação, árvore, parede de pedra, pisantes e seixos revisados; circulação e luminárias mantidas | 377.165 triângulos / 38 superfícies |
| Garagem | Modelos completos de Tiggo e Volvo, com rodas, carroceria, interiores e detalhes; posições e corredor central preservados | 366.990 triângulos / 48 superfícies |

São contagens de recursos antes dos LODs, com o escopo de cada conjunto descrito nos documentos de qualidade. Não são medições de FPS ou consumo de GPU. Os modelos antigos correspondentes são suprimidos ou particionados antes da adição dos novos.

Os **banheiros e a circulação mantêm a geometria original**, com acabamento dos pisos e paredes, madeira na bancada do lavabo do escritório e gesso no perfil do corredor. Não houve remodelagem completa dos banheiros. O tapete e a banqueta da suíte também conservam sua geometria anterior, com tratamento de material.

Os **13 ambientes e os IDs de móveis permanecem compatíveis com os layouts salvos**. Materiais e estados editáveis são individuais; malhas de peças repetidas e texturas são compartilhadas. O jardim não tem colisão por folha ou pedrinha. A marcenaria e os veículos usam colisores simples nos componentes sólidos.

Detalhes: [cozinha](docs/kitchen/QUALITY.md), [quartos e escritório](docs/private-rooms/QUALITY.md), [jardim e garagem](docs/outdoors/QUALITY.md).

## Apresentação e interações preservadas

- **60 luminárias reais** conectadas à geometria visível, incluindo os três abajures. Clique curto liga/desliga; escolhas manuais sobrevivem à troca de atmosfera e ao salvamento.
- **TV e soundbar** continuam sincronizadas, com tela ambiente, indicador, backlight e notas musicais. A mídia ainda é uma simulação visual local, sem reprodução real de música, vídeo ou Spotify.
- **Cortina** continua abrindo/fechando por clique com animação reversível, prévia no controle e desfazer/refazer.
- **Contexto pelas janelas:** cozinha e ala principal conservam o pátio; escritório, hóspedes e corredor conservam o jardim de inverno durante o isolamento do cômodo.
- **Luz suave:** seis fontes difusas de alcance limitado nas aberturas existentes, sem sombras adicionais. A cortina da sala afeta somente a luz da própria sala. Os vidros arquitetônicos deixam passar a luz e continuam sólidos para a caminhada.
- **Mesmo app:** fullscreen, interface, bundle ID `work.lucascruz.home`, ícone do Dock e pasta de layouts `HomeSweetHome` preservados.

Os reflexos locais continuam desligados por padrão (`home/rendering/local_reflections=false`). Reflexos do céu, materiais, iluminação e sombras diretas permanecem ativos. A estrutura do probe segue preparada para avaliação posterior nos Macs.

## Verificações e fechamento

As suítes específicas passaram: **87 verificações da cozinha**, **264 dos quartos/escritório**, **78 do jardim/garagem** e **191 da apresentação entre ambientes**. Esta última encontrou ponto de entrada de caminhada com apoio real e cápsula livre nos **13 ambientes**; isso não equivale a percorrer todas as rotas da casa. Ela também verifica a correção de filtragem nos três acabamentos da cozinha e nas duas pinturas dos carros, mantendo as propriedades originais e os mapas reais dos tecidos.

O gate consolidado final da versão 0.8 passou com **1.991 verificações distintas, em 18 suítes**, além de **70 verificações repetidas da cortina com quadros lentos**, sem falhas e com saída zero. A exportação e a inicialização do pacote também passaram. A evidência de execução e do empacotamento está registrada em [VALIDATION.md](docs/VALIDATION.md).

**Integração e correção visual concluídas:** as manchas pretas na coifa, no cooktop e nas carrocerias foram resolvidas nas capturas da engine. O defeito foi isolado na filtragem anisotrópica de materiais sem mapa de cor no renderizador inspecionado. Esses materiais passam a usar filtragem com mipmaps; os mapas reais continuam com anisotropia. Cores, opacidade, rugosidade e resposta metálica originais foram preservadas, com iluminação normal dos materiais.

As [seis capturas dos ambientes integrados](docs/rooms/README.md) foram feitas no app de produção em 1440 × 900, com Forward+ e Vulkan por software. Mantêm geometria, materiais e iluminação da produção; documentam a composição e a correção observada, sem medir desempenho nativo no Mac.

Metal, Retina, trackpad, aquecimento, FPS sustentado e a primeira atualização do app instalado serão revistos nos computadores de Lucas e Fernanda depois desta rodada. A meta continua 60 FPS; não há benchmark nativo confirmado.

## Publicação e entrega

O **Home 0.8.0** foi exportado e verificado como aplicativo universal arm64/x86_64, mantendo o ícone existente. O conteúdo do próprio PCK iniciou fora do checkout e concluiu a construção da casa. O pacote `Home-macOS.zip` substitui a entrega anterior; tamanho e SHA-256 estão em [VALIDATION.md](docs/VALIDATION.md).

A integração do GitHub voltou a recusar uma gravação real com **403 — Resource not accessible by integration**; a tentativa de push pelo terminal também parou por falta de login neste ambiente. O remoto já contém a etapa 0.7; a publicação da 0.8 continua pendente. `Home-source-update.zip` entrega o avanço a partir de `742385b` para atualizar a mesma pasta existente e usar o acesso Git do Mac. Nenhum dos pacotes cria outro projeto ativo.

O app usa assinatura ad hoc, sem notarização Apple. O atualizador depende de uma release publicada com sucesso, não apenas de um commit. A pasta do Finder e o aplicativo instalados no Mac não são diretamente acessíveis nesta sessão; não estão declarados atualizados automaticamente.

## Próximas tarefas

1. **Publicar a etapa 0.8:** enviar o avanço de código e concluir a release no GitHub. O app universal e o pacote incremental seguem o mesmo fluxo de entrega; integração, correção de renderização e verificações já estão concluídas.
2. **Completar o acabamento visual restante:** os banheiros e o closet ainda usam a base de geometria anterior. Eles precisam de uma rodada própria de modelos e detalhes, além do refino global de espelhos e reflexos.
3. **Revisar a casa nos Macs:** aparência em Metal, fullscreen, Retina, mouse/trackpad, tempo de quadro, memória e aquecimento. Confirmar a atualização do mesmo app e avaliar reflexos locais antes de reativá-los.
4. **Mídia e ambiente:** reprodução real na TV/soundbar, eventual Spotify, clima e outros recursos do app anterior. Pelinhos individuais de tecido e animação de vegetação permanecem fora desta rodada.
5. **Compartilhamento e acessibilidade:** sincronização automática entre Macs, acesso completo por teclado e tecnologia assistiva; importação/exportação manual de layout já existe.
6. **iPad/iPhone:** retomar depois da consolidação nos Macs.
