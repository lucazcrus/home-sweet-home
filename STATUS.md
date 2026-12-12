# Home — estado do projeto

Atualizado em 12 de dezembro de 2026. **Fonte atual: 0.10.0.** Um único projeto Godot na raiz do repositório, para uso pessoal nos Macs de Lucas e Fernanda. iPad e iPhone continuam adiados.

## Tarefa concluída — acabamento da experiência e preparação de medição nos Macs

| Frente | Entrega de 0.10 |
| --- | --- |
| Navegação | Cliques com pequenos tremores não deslocam a câmera; rolagem horizontal do trackpad funciona; a planta permanece superior; o zoom em Walk é suave |
| Interface | Textos legíveis em janelas de 1000 × 680, preservando a escala anterior em janelas maiores; painel opcional de gráficos/medição no menu Home ou F3 |
| Qualidade | Detailed preserva o padrão anterior; Balanced reduz escala 3D/reflexos; Quiet acrescenta limite de 30 FPS e sombreamento mais simples |
| Desempenho | Gravação local de 30 segundos com aquecimento, pausa, cancelamento, contexto por ambiente/perfil e relatório copiável/exportável |
| Espelhos | O oval original da penteadeira agora reflete o quarto; quatro faces compartilham um único buffer, com orçamento limitado |
| Publicação | Corrigido o conflito Control + 3 detectado pelo CI do macOS, que interrompia a release; o gate foi mantido e ampliado |

### Perfis por Mac

| Perfil | Resolução 3D | Limite em primeiro plano | Reflexo ativo |
| --- | ---: | ---: | --- |
| Detailed — padrão | 100% | 60 FPS | até 640 px / 15 atualizações por segundo |
| Balanced | 85% | 60 FPS | até 480 px / 12 atualizações por segundo |
| Quiet | 75% | 30 FPS | até 320 px / 8 atualizações por segundo |

A UI continua em resolução integral. Cada Mac salva seu perfil em `graphics.cfg`, separado dos layouts. A iluminação base, tintas, texturas e colisões permanecem; Quiet desliga o efeito de oclusão em tela. Os limites são configurações, não benchmarks. Segundo plano usa limite de 15 FPS e pausa reflexos, restaurando o perfil ao retornar.

**Record 30 seconds** registra intervalos reais entre quadros, sem usar o delta limitado da engine como cronômetro. A UI distingue Live do relatório concluído. A amostra exclui aquecimento/tempo em segundo plano e preserva travamentos reais; trocas de ambiente e qualidade ficam no contexto. Não há envio automático, medição de temperatura/energia, tempo isolado de GPU ou leitura de RAM total. Memória indisponível aparece como indisponível. Detalhes em [PERFORMANCE-RECORDER.md](docs/PERFORMANCE-RECORDER.md).

## Estado da casa

Os 13 ambientes, 27 móveis com IDs estáveis e 62 luminárias reais continuam integrados. Sala/jantar, cozinha, suíte, hóspedes, escritório, jardim de inverno, garagem, banheiros e closet mantêm os recursos revisados. Cortina, cliques nas luzes, TV/soundbar visual, materiais independentes, histórico e layouts versão 1 permanecem.

A reflexão nova usa a face original de 48 triângulos do espelho oval; nenhum GLB foi alterado nesta tarefa. Vaso e folhas próximos mantêm seus materiais. A iluminação já suave foi preservada após inspeção, sem reduzir globalmente a exposição. [Capturas desta revisão](docs/experience/README.md), [ambientes](docs/rooms/README.md) e [banheiros/closet](docs/bathrooms/README.md) documentam aparência, decisões de modelagem e limitações.

## Verificação

O gate consolidado passou **2.647 verificações em 27 suítes**, além de **70 repetições com quadros lentos**, sem falhas ou erros de script. Passaram também 14 testes do atualizador e 6 do pacote. O **Home 0.10.0 universal** foi exportado e seu PCK iniciou fora do checkout, construindo a casa com os novos serviços. O mesmo bundle ID `work.lucascruz.home`, ícone e diretório de layouts permanecem.

Capturas usam Godot real com renderização por software. Comprovam a composição inspecionada, não FPS, Metal, Retina ou aquecimento dos Macs. Evidências, contagens e checksum: [VALIDATION.md](docs/VALIDATION.md).

## GitHub e atualização do aplicativo

O `main` remoto foi confirmado em **64fa4596de5caff938ec403be0677353f89d8225**, a etapa 0.9. Portanto, banheiros/closet já chegaram ao GitHub. A execução [48988417754](https://github.com/lucazcrus/home-sweet-home/actions/runs/48988417754) falhou no teste nativo de atalhos antes de exportar/publicar. A release observada ainda era **v0.4.1**. O conflito está corrigido no código 0.10 e precisa passar por uma nova execução no Mac do CI.

Nesta rodada, uma gravação real pela conexão do GitHub voltou a retornar **403 — Resource not accessible by integration**. A publicação de 0.10 permanece pendente; o pacote incremental usa a mesma pasta e o acesso Git já configurado no Mac. A pasta do Finder e o aplicativo instalados no Mac não são diretamente acessíveis nesta sessão.

O instalador reutiliza a instalação existente; o atualizador consulta releases a cada seis horas, espera o app fechar e substitui o mesmo caminho. Isso preserva o Dock. A geração local de um ZIP e um commit remoto são etapas diferentes de uma release publicada ou atualização efetivamente instalada.

## Próximas tarefas

1. **Publicação e aceitação nos Macs:** enviar 0.10, concluir o CI/release e confirmar o update no mesmo app. O painel agora permite registrar o desempenho real sem terminal; aparência em Metal/Retina, conforto do trackpad e aquecimento continuam pendentes de uso nativo.
2. **Mídia real:** fazer TV/soundbar reproduzirem conteúdo de verdade. Hoje são uma simulação visual sincronizada com notas musicais, sem áudio/vídeo/Spotify.
3. **Acabamento de ambiente:** calibrar com dados dos Macs; clima e vegetação animada, detalhes retidos e interações adicionais de portas/gavetas/torneiras seguem separados. Não há pelos individuais de tecido.
4. **Compartilhamento e acessibilidade:** sincronização automática de layouts entre Macs e acesso completo por teclado/tecnologia assistiva. Importação/exportação manual já existe.
5. **iPad/iPhone:** retomar depois de consolidar os Macs.
