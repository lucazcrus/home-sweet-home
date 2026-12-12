# Home — estado do projeto

Atualizado em 12 de dezembro de 2026. **Fonte atual: 0.7.0.** Um único projeto Godot na raiz do repositório, para uso pessoal nos Macs de Lucas e Fernanda. iPad e iPhone continuam adiados.

## Base e organização

O trabalho avançado do Mac foi preservado em `7f52da2` e integrado ao Godot. O GitHub foi conferido novamente em `d4a41a47b1db424c58479b1a15bcc62cd8685922` nesta rodada. As etapas locais 0.6 e 0.7 ainda precisam chegar ao remoto; a reconciliação antiga de históricos já terminou.

O projeto editável continua em `project.godot`, neste repositório. O ZIP do aplicativo contém o executável e seu instalador; ele não substitui a pasta do código. Modelos e estudos originais permanecem como fontes de autoria, e o histórico guarda o runtime React/Swift anterior.

## Etapa concluída — marcenaria, pendente e objetos interativos

| Tarefa | Estado e evidência |
| --- | --- |
| Rack, buffet e pendente | Três modelos revisados integrados: 106.972 triângulos / 14 superfícies; posições e painel da TV preservados |
| Substituição da geometria antiga | Seis caixas originais do rack e 12.844 triângulos do buffet/pendente removidos por seleção exata; 22 colisores simples nos dois armários |
| Quadros e estante | Molduras, livros e plantas separados em um asset que acompanha paredes ocultas; cores originais e folhas sem colisão preservadas |
| Luminárias | 58 peças reais, incluindo três abajures: clique curto liga/desliga luz e emissão próprias; escolhas manuais sobrevivem à troca de atmosfera |
| TV e soundbar | Clique em qualquer uma aciona as duas e o backlight existente; tela ambiente animada, indicador e notas musicais discretas |
| Mídia sem duplicação | Removidos precisamente 300 triângulos da TV antiga e 300 da soundbar simplificada embutidas no batch; painel e difusor originais preservados |
| Cortina na cena | Clique no tecido abre/fecha com animação reversível; alvos acompanham as duas partes e deixam o vão aberto livre |
| Navegação e edição | Arrastar continua navegando ou movendo o móvel; gesto que volta ao ponto inicial não vira clique; paredes e móveis visíveis bloqueiam ações atrás deles |
| Histórico e salvamento | Luzes, TV/soundbar e cortina participam de desfazer/refazer e do layout; arquivos versão 1 anteriores continuam válidos |
| Interface | Dica discreta junto ao ponteiro, confirmação curta e ajuda atualizada; fullscreen e estrutura visual existente preservados |
| Mesmo app no Dock | Bundle ID, ícone, pasta de dados e mecanismo de atualização no caminho existente preservados |

A TV apresenta uma animação ambiente local. **Não há reprodução real de música, vídeo ou Spotify nesta etapa.** As notas da soundbar indicam o estado ligado.

## Qualidade visual e desempenho

A marcenaria foi extraída do modelo revisado do projeto, com madeira, ferragens, palhinha e detalhes preservados. O restante do lote estático foi particionado sem perder seus atributos. O balanço original de 31.900 triângulos é: 2.460 residuais, 15.992 redistribuídos para as paredes, 12.844 substituídos de buffet/pendente, 600 substituídos de mídia e quatro faces dos quadros repostas pelo SVG.

As luminárias usam fontes locais de alcance limitado; apenas o pendente acrescenta uma sombra individual. Os fades terminam sem processamento contínuo. A animação da mídia para quando desligada, oculta ou em segundo plano. Os arrays temporários usados para identificar luminárias são liberados após o registro.

**Decisão provisória de renderização:** reflexos locais da sala estão desativados por padrão (`home/rendering/local_reflections=false`). A revisão Forward+ mostrou artefatos pretos extensos; ocultar apenas esse probe eliminou o problema. Reflexos do céu, materiais, iluminação suave e sombras diretas foram mantidos. As comparações não provaram a causa interna da engine. A estrutura do probe continua preparada para avaliação posterior nos Macs, com atualização por eventos quando explicitamente habilitada.

## Validação e entrega

O gate completo passou **1.370 verificações distintas** em 14 suítes do Godot, além de **70 verificações da cortina com quadros lentos**. Também passaram **14 testes do atualizador** e **6 de empacotamento**. Capturas finais reais em Forward+/Vulkan não apresentaram os artefatos do probe ou duplicações de mídia. Detalhes em [VALIDATION.md](docs/VALIDATION.md).

O **Home 0.7.0** foi exportado como app universal arm64/x86_64 com o ícone existente. O PCK empacotado iniciou e foi validado fora do checkout. Isso não comprova lançamento ou desempenho no macOS: a verificação nativa de assinatura é feita no workflow Mac, e Metal, Retina, trackpad, aquecimento e FPS ainda precisam ser observados nos computadores de Lucas e Fernanda. O alvo continua 60 FPS.

A integração do GitHub voltou a recusar uma gravação real com **403 — Resource not accessible by integration**. Publicação remota continua pendente. O pacote incremental `Home-source-update.zip` reúne as etapas 0.6 e 0.7 a partir de `d4a41a4`, para atualizar a mesma pasta local e usar o Git autenticado do Mac. O executável atualizado permanece em `Home-macOS.zip`. Nenhum dos pacotes cria outro projeto ativo.

O app usa assinatura ad hoc, sem notarização Apple. Identidade: `work.lucascruz.home`; layouts: `HomeSweetHome`. O atualizador depende de uma release publicada com sucesso, não apenas de um commit. A pasta do Finder e o app instalados no Mac não são diretamente acessíveis nesta sessão.

## Próximas tarefas

1. **Revisão visual e desempenho nos Macs:** validar esta sala completa em Metal, fullscreen, Retina e mouse/trackpad; medir FPS, tempo de quadro e memória. Confirmar a primeira atualização do mesmo app e investigar os reflexos locais antes de reativá-los.
2. **Demais ambientes:** migrar progressivamente os modelos revisados de cozinha, escritório, quartos, jardim e garagem, preservando IDs e layouts. As luminárias atuais já respondem ao clique; isso não equivale à revisão visual completa desses cômodos.
3. **Mídia e ambiente:** reprodução real na TV/soundbar, eventual Spotify, clima e outros recursos do app anterior. Pelinhos individuais do tecido permanecem adiados até haver orçamento de desempenho medido.
4. **Compartilhamento e acessibilidade:** importação/exportação manual de layout entre Macs já funciona; sincronização automática, acesso completo por teclado e tecnologia assistiva seguem pendentes.
5. **iPad/iPhone:** retomar depois da consolidação nos Macs.
