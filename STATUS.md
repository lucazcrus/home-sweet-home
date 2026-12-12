# Home — estado do projeto

Atualizado em 12 de dezembro de 2026. **Fonte atual: 0.12.0.** Um único projeto Godot na raiz, para uso pessoal nos Macs de Lucas e Fernanda. iPad e iPhone continuam adiados.

## Esta rodada — continuação da tarefa 3

| Frente | Entrega | Situação |
| --- | --- | --- |
| Cozinha | Três gavetas centrais da ilha abrem individualmente 34 cm; interiores ocos e corrediças; frentes e puxadores originais | Implementado e verificado na engine |
| Closet | As três gavetas abrem individualmente 28 cm; fundo, laterais e traseira modelados | Implementado e verificado na engine |
| Interação | Clique curto, dica no ponteiro, animação reversível, colisão e pausa por obstrução | Os seis alvos usam o mesmo fluxo de Explore/Edit/Walk |
| Continuidade | Salvamento e desfazer/refazer independentes; arquivos antigos recebem novas gavetas fechadas | Verificado na aplicação de produção |
| Recursos | +6.036 triângulos e +18 superfícies nos dois conjuntos; sem novas luzes ou buffers de reflexo | Animação suspensa quando oculta ou em segundo plano; nenhuma atualização contínua quando parada |
| Entrega | Aplicativo universal 0.12.0 exportado e iniciado a partir de seu próprio pacote | Código e ZIP prontos; publicação remota ainda não confirmada |
| Medição nos Macs | Amostra local de 30 segundos ainda disponível em F3 | Lucas escolheu medir depois; não bloqueia esta entrega |

### Como usar

Na cozinha, clique em uma das **três gavetas centrais da ilha**. No closet, clique em uma das **três gavetas abaixo das prateleiras**. Cada frente ou puxador tem seu próprio alvo e mostra a ação disponível. Um clique abre ou fecha; um arrasto continua navegando ou editando móveis. As outras frentes da ilha e os eletrodomésticos permanecem fixos nesta rodada.

A abertura parte da posição atual e pode ser invertida durante a animação. A geometria, os alvos e os colisores se movem juntos. Móveis, a pessoa em Walk e outras peças móveis podem bloquear o percurso. Um obstáculo que entra durante o movimento pausa a gaveta, que continua quando o espaço é liberado.

Os nove estados de peças interativas são salvos no mesmo layout: porta do box, gaveta inferior da bancada, torneira e seis novas gavetas. Um arquivo 0.11 conserva suas escolhas anteriores e recebe as novas gavetas fechadas. Importações inválidas ou obstruídas não alteram parcialmente a casa; desfazer/refazer bloqueado conserva sua ação para tentar novamente.

[Acabamento, comportamento e capturas](docs/cabinetry/README.md) · [Cozinha](docs/kitchen/QUALITY.md) · [Closet](docs/bathrooms/CLOSET.md).

## Entregas anteriores mantidas

**Room settings → Weather** oferece Clear, Cloudy e Rain, independentemente de Day/Evening/Night. A chuva permanece no pátio/piscina, jardim de inverno e jardim frontal, mesmo quando a cobertura é escondida. As plantas exteriores selecionadas recebem brisa discreta; Quiet as mantém estáticas. As escolhas manuais das 62 luminárias continuam preservadas.

Luminárias, TV/soundbar, cortinas, porta do escritório e as três peças do banheiro mantêm seus controles. A TV/soundbar ainda indicam funcionamento visualmente, sem reprodução real de mídia. A interface segue em inglês, com controles compactos, tela cheia e a mesma identidade de aplicativo/Dock.

| Perfil | Escala do 3D | Limite em primeiro plano | Gotas máximas | Reflexo ativo |
| --- | ---: | ---: | ---: | --- |
| Detailed | 100% | 60 FPS | 600 | até 640 px / 15 atualizações/s |
| Balanced | 85% | 60 FPS | 400 | até 480 px / 12 atualizações/s |
| Quiet | 75% | 30 FPS | 160 | até 320 px / 8 atualizações/s |

A UI mantém sua resolução. Esses valores são configurações e limites de recursos, não resultados de desempenho dos Macs. A chuva, a vegetação e a água pausam quando ocultas ou em segundo plano. As gavetas paradas não mantêm animação ou pedidos contínuos de reflexo; os quatro espelhos continuam compartilhando um único buffer.

## Verificação

O gate completo passou **3.334 verificações em 33 suítes**, mais **70 repetições da cortina com quadros lentos**, sem falhas nem erros registrados pela engine. O atualizador passou **14/14 testes**, e o pacote **7/7**. O aplicativo exportado iniciou fora do projeto e abriu gavetas reais da cozinha e do closet usando seus próprios recursos.

As capturas foram inspecionadas no Godot real, com Forward+ e Compatibility por software. Confirmam os estados mostrados e a saída desses renderizadores; não medem Metal, trackpad, aquecimento ou consumo nos Macs. [Evidência completa](docs/VALIDATION.md).

## GitHub e atualização do mesmo app

O main remoto foi reconfirmado em **e782c57**, fonte 0.10; a release publicada observada continua **v0.4.1**. A execução [48991619894](https://github.com/lucazcrus/home-sweet-home/actions/runs/48991619894) passou os testes nativos, a exportação e a assinatura, mas parou na ordem incorreta de argumentos do lipo. A correção local **0495937** permanece incluída.

A última gravação pelo conector retornou **403 — Resource not accessible by integration**, e o terminal não tinha autenticação de envio. A fonte 0.11–0.12 ainda não tem publicação confirmada. O pacote incremental reúne as duas etapas e atualiza a mesma pasta home-sweet-home pelo acesso Git já configurado no Mac.

O instalador do aplicativo preserva seu local, ícone, identidade work.lucascruz.home e layouts. A atualização automática depende de uma release concluída; a consulta ocorre a cada seis horas e a substituição espera o app estar fechado. A pasta do Finder e os aplicativos instalados nos Macs não são diretamente acessíveis nesta sessão.

## O que falta

1. **Publicação e aceitação nos Macs:** enviar o código, obter CI/release concluídos e confirmar a atualização do app existente. Medição de desempenho, uso de trackpad e aparência nativa aguardam a avaliação local combinada.
2. **Mídia real:** reprodução de áudio/vídeo na TV/soundbar e eventual integração Spotify.
3. **Acabamento restante:** calibrar materiais e luz com referências e a amostra dos Macs; ampliar interações para outras portas e armários. As seis gavetas desta rodada estão concluídas. Porta de correr do closet, portas de eletrodomésticos, respingos/poças e fios individuais de tecido continuam separados.
4. **Compartilhamento e acessibilidade:** sincronização automática de layouts e navegação completa por teclado/tecnologia assistiva; importação/exportação manual já existe.
5. **iPad/iPhone:** retomar depois de consolidar os Macs.
