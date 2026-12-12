# Home — estado do projeto

Atualizado em 12 de dezembro de 2026. Um único projeto Godot na raiz do repositório, para uso pessoal nos Macs de Lucas e Fernanda. iPad e iPhone continuam adiados.

## Base e organização

O trabalho avançado do Mac foi preservado em `7f52da2` e integrado ao Godot. O GitHub foi conferido em `d4a41a47b1db424c58479b1a15bcc62cd8685922` antes desta rodada: a atualização anterior chegou ao `main`. A reconciliação de históricos terminou; os antigos integradores não são mais necessários.

O projeto editável continua em `project.godot`, neste repositório. O ZIP do app contém o executável e o instalador. A pasta do aplicativo não substitui a pasta do código. Assets e estudos originais continuam preservados, e o histórico guarda o runtime React/Swift anterior.

## Etapa concluída — acabamento da sala e integração do jantar

| Tarefa | Estado e evidência |
| --- | --- |
| Base Godot, fullscreen, Explore/Edit e navegação | Preservados; regressões de input, física e preferências passaram |
| Piso, rodapés, caixilho e encontro do forro | Implementados sobre as dimensões existentes: 278 triângulos / 7 superfícies, sem novos colisores |
| Vidro e exterior da sala | Vidro com uma superfície óptica e colisor original; jardim, acesso e peitoril reais ficam visíveis ao isolar a sala |
| Cores dos assets estáticos | Corrigida falha de importação: as cores dos vértices existiam, mas eram ignoradas. Folhagem, madeira, pedra e acessórios recuperaram as cores originais |
| Cortina | Dobras, normais, barra, cabeçalho, trilho e cursores refinados; encaixe na reentrância existente, sem mudar poltronas; barra 20 mm acima do piso |
| Mesa e seis cadeiras de jantar | Modelos revisados integrados, com IDs/poses preservados, pivôs corrigidos e colisores compostos compatíveis |
| Organização dos móveis | 8 templates para 14 instâncias; 7 GLBs legados substituídos e seus arquivos de importação removidos |
| Materiais e tint | Geometria compartilhada entre cadeiras; cor independente, preservando tecido, metal e acessórios |
| Limites de geometria | Estar mantém 245.840 triângulos / 35 superfícies; jantar tem limite próprio, com 74.916 / 40 |
| Build automático | Corrigido teste temporal da cortina que bloqueou o workflow anterior; agora a animação é amostrada de forma determinística e testada também a 1 quadro simulado/s |
| Mesmo app no Dock | Bundle ID, ícone, pasta de dados e mecanismo de substituição no caminho existente preservados |

O acabamento desta rodada está integrado à cena real. Isso ainda não significa que toda a sala atingiu a referência visual ou que a aparência e a velocidade tenham sido aceitas nos Macs.

## Validação

As dez suítes do Godot somam **1.077 verificações distintas**, sem falhas; o gate repete mais **70 verificações da cortina com quadros lentos**. A execução gráfica da cortina passou **73 verificações**, incluindo os buffers reais das ferragens instanciadas. Também passaram **14 testes do atualizador** e **6 de empacotamento**. O relatório e as capturas estão em [`docs/VALIDATION.md`](docs/VALIDATION.md).

A revisão gráfica usa o próprio Godot, incluindo Forward+ por Vulkan com renderização de software. Ela verificou a composição, os materiais, a janela e as cores recuperadas. Não é um benchmark de GPU Apple. O alvo continua 60 FPS; taxa, consumo, Retina e frame pacing precisam ser medidos nos Macs.

O run anterior do GitHub, [48925106056](https://github.com/lucazcrus/home-sweet-home/actions/runs/48925106056), parou no teste intermediário da cortina, antes da exportação e publicação. A correção mantém a asserção da pose intermediária e usa o próprio Tween com passo controlado; não desativa o teste. Um push só produz atualização para o app depois que o workflow completo publica a release com sucesso.

O app usa assinatura ad hoc, sem notarização Apple. A identidade permanece `work.lucascruz.home` e os layouts ficam em `HomeSweetHome`. Publicação ou agendamento do atualizador não comprovam, por si só, instalação no Mac do usuário.

**Entrega desta rodada:** o Home 0.6.0 foi exportado e o PCK empacotado iniciou corretamente fora do checkout. A gravação no GitHub voltou a ser recusada com `403 — Resource not accessible by integration`; o terminal não tem credenciais de push. A publicação remota está pendente. `Home-source-update.zip` entrega somente a diferença a partir de `d4a41a4`, para atualizar a pasta existente e enviar pelo Git autenticado do Mac. Não é outra cópia do projeto.

## Próximas tarefas

1. **Marcenaria e pendente da sala:** separar precisamente rack, buffet e pendente dos batches antigos e instalar os modelos revisados já disponíveis. Preservar painel da TV, posições e passagens; eliminar a geometria anterior antes de adicionar a nova. Quadros e parte da marcenaria também precisam dessa separação para acompanhar corretamente paredes ocultas.
2. **Revisão visual e desempenho nos Macs:** observar Metal, tela cheia, trackpad/mouse, luz e cores; medir custo em Retina antes de decidir resolução, sombras, reflexos e detalhes. Confirmar a primeira atualização automática do mesmo app.
3. **Demais ambientes:** migrar progressivamente os modelos revisados de cozinha, escritório, quartos, jardim e garagem. A restauração de cores estáticas não equivale à troca de todos esses modelos.
4. **Interações e recursos restantes:** priorizar mídia, Spotify, clima e recursos do app anterior; simulação de pelinhos individuais ainda não foi implementada.
5. **Compartilhamento e acessibilidade:** exportação/importação de layout entre Macs já existe; sincronização automática, teclado completo e tecnologia assistiva seguem pendentes.
6. **iPad/iPhone:** retomar depois da consolidação nos Macs.

A pasta de trabalho desta sessão contém o projeto atualizado. A pasta do Finder e o app instalados no Mac não são diretamente acessíveis nesta sessão. O estado deles depende da atualização local ou do retorno do usuário; Git e releases registram entregas diferentes, respectivamente código e executável.
