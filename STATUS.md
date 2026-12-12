# Home — estado do projeto

Atualizado em 12 de dezembro de 2026. **Fonte atual: 0.9.0.** Um único projeto Godot na raiz do repositório, para uso pessoal nos Macs de Lucas e Fernanda. iPad e iPhone continuam adiados.

## Organização e entrega

O projeto editável continua neste repositório, com entrada em `project.godot`. O ZIP do aplicativo contém o executável e instalador. O pacote incremental de código atualiza a mesma pasta existente. O trabalho anterior do Mac foi preservado no histórico; modelos de autoria permanecem como fontes, sem outro runtime ativo.

O GitHub `main` foi conferido nesta rodada em **`742385bf5b2ec81d545099795e9ac049aef2cabb`**, etapa 0.7. A etapa 0.8 está no commit local `315d3596c13318d026f397a978f932e2072635a1`; esta entrega inclui também os novos banheiros/closet. Nesta rodada, uma gravação real de `project.godot` pela conexão do GitHub voltou a retornar **403 — Resource not accessible by integration**. A publicação segue pendente, e o pacote incremental mantém o caminho de atualização pelo acesso Git do Mac. A revisão pessoal no Mac continua depois da rodada dos ambientes, conforme pedido de Lucas.

## Tarefa atual — banheiros e closet

| Ambiente | Implementação | Orçamento do conjunto |
| --- | --- | --- |
| Banheiro da suíte | Bancada em carvalho, tampo recortado, cuba profunda, misturador, gavetas/puxadores, espelho e iluminação; box de vidro com ferragens, chuveiro, mangueira e ralo; WC suspenso | 33.180 triângulos / 24 superfícies |
| Lavabo do escritório | Cuba e vaso com cavidades reais, bancada flutuante, torneira, espelho, luz e acessórios | 17.666 triângulos / 10 superfícies |
| Lavabo dos hóspedes | Equipamentos equivalentes e porta/batentes originais preservados por triângulo | 17.726 triângulos / 11 superfícies |
| Closet | Quatro módulos, gavetas, prateleiras, cabideiros, roupas, cabides, sapatos e caixas; barra de luz clicável e porta original | 61.940 triângulos / 15 superfícies |

As quatro coleções somam **130.512 triângulos / 60 superfícies** antes dos LODs. São contagens de recursos, sem equivalência a FPS. Mipmaps e compartilhamento de materiais/mapas evitam custo desnecessário, e a física usa caixas nos componentes sólidos, sem colisão por roupa, cabide ou pequeno acessório.

**Decisões de projeto explícitas:** não havia marcenaria dentro do closet nem vaso na suíte na fonte antiga. Esses itens são propostas novas dentro do espaço disponível. A bancada e o box mantêm suas projeções originais. A divisória entre closet e banheiro, antes completamente fechada, passa a ter um vão de 0,78 × 2,20 m, conservando o plano e a espessura da parede. O banheiro recebeu porcelanato fino sobre a laje original e acabamento no caixilho da janela existente. Isso não é documentação executiva ou verificação de normas construtivas.

Folhas e um caule do pátio que penetravam a parede do banheiro foram recortados dentro da própria parede; a vegetação externa e seus atributos de origem permanecem preservados.

A porta/guarnições do closet foram separadas exatamente do lote antigo do quarto: 324 triângulos mudam de classificação; 3.296 continuam no quarto. Penteadeira, plantas, espelho oval e três IDs de luz da penteadeira permanecem preservados.

Detalhes, hipóteses e capturas da engine em [banheiros e closet](docs/bathrooms/README.md).

## Interações e apresentação

- **62 luminárias reais** vinculadas à geometria. Os IDs dos lavabos permanecem; as novas luzes são `primary-bath-mirror` e `closet-north-strip`. Os lavabos sem janela e o closet têm luz automática suave em Day. Desligar manualmente zera luz e emissão; essa escolha continua salva.
- **Três espelhos com reflexão real** reutilizam uma câmera e um buffer. No máximo um reflexo ativo, até 640 pixels na maior dimensão e 15 atualizações por segundo durante movimento. A cena parada, invisível ou em segundo plano interrompe atualizações. Luz, edição, desfazer/refazer e cancelamento de arrasto atualizam o reflexo.
- **Vidro físico e óptico:** o box permanece sólido para a caminhada, mas transparente para a visibilidade dos reflexos e cliques. Paredes cortadas conservam colisão, sem bloquear opticamente trechos que foram ocultados.
- **TV/soundbar:** preservadas, sincronizadas com indicador e notas musicais. Ainda é uma animação local, sem reprodução real de música/vídeo/Spotify.
- **Cortina:** clique com abertura/fechamento reversível, controle contínuo e desfazer/refazer preservados.
- **Mesmo aplicativo:** fullscreen, interface, bundle ID `work.lucascruz.home`, ícone do Dock e pasta de layouts `HomeSweetHome` permanecem.

Os 13 ambientes e 27 IDs de móveis continuam compatíveis com os layouts salvos. O espelho oval antigo do quarto mantém o acabamento anterior; a nova reflexão plana não foi aplicada a todos os materiais metálicos. O probe cúbico local segue desligado por padrão, independentemente dos três novos espelhos.

## Etapas anteriores mantidas

Cozinha, quarto principal, hóspedes, escritório, jardim de inverno e garagem continuam com os modelos revisados da etapa 0.8. A sala/jantar mantém os móveis, arquitetura, cortina, TV, soundbar e luminárias revisados. A correção de filtragem anisotrópica nos materiais sem textura continua ativa; mapas reais preservam anisotropia e cores/PBR originais.

As seis capturas da etapa anterior estão na [galeria dos ambientes](docs/rooms/README.md). A circulação geral, tapete/banqueta retidos da suíte e parte do contexto externo conservam suas geometrias anteriores, sem alegação de remodelagem completa desses itens.

## Verificação e publicação

O gate consolidado passou com **2.404 verificações em 23 suítes**, mais **70 repetições da cortina com quadros lentos**, sem falhas. Passaram também 14 testes do atualizador e 6 do empacotamento. As evidências e os checksums estão em [VALIDATION.md](docs/VALIDATION.md). Capturas usam Godot real com Forward+ e Vulkan por software. Elas documentam a aparência nessa configuração e não medem o desempenho de Metal.

O **Home 0.9.0 universal** foi exportado e verificado para arm64/x86_64. O próprio PCK iniciou fora do checkout e concluiu a construção da casa; o mesmo ícone e bundle ID permanecem. A publicação remota depende do acesso Git e de uma release concluída. O atualizador verifica releases a cada seis horas, espera o app fechar e substitui o mesmo caminho. Um commit sozinho não significa que o app do Mac já foi atualizado. A pasta do Finder e o aplicativo instalados no Mac não são diretamente acessíveis nesta sessão.

## Próximas tarefas

1. **Publicação:** enviar as etapas 0.8/0.9 e concluir a release; o pacote incremental usa a mesma pasta e o acesso Git já configurado no Mac.
2. **Revisão final nos Macs:** conferir aparência em Metal/Retina, fullscreen, navegação e trackpad; medir tempo de quadro, memória e aquecimento e confirmar a atualização no mesmo app. A meta segue 60 FPS, ainda sem benchmark nativo confirmado.
3. **Acabamento global:** calibrar materiais, iluminação e reflexos a partir da visão da casa completa; refinar eventuais elementos retidos e o espelho da penteadeira. Gavetas, torneiras, descarga e porta do box/closet não ganharam novas animações nesta etapa.
4. **Mídia e ambiente:** reprodução real na TV/soundbar, eventual Spotify, clima e animação de vegetação. Pelinhos individuais de tecido continuam fora do escopo entregue.
5. **Compartilhamento e acessibilidade:** sincronização automática entre Macs e acesso completo por teclado/tecnologia assistiva. Importação/exportação manual de layout já existe.
6. **iPad/iPhone:** retomar depois da consolidação nos Macs.
