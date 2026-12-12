# Home — estado de integração

Atualizado em 11 de dezembro de 2026. Desenvolvimento de **um único projeto
Godot**, destinado aos Macs de Lucas e Fernanda.

## Recuperação do projeto local

O projeto local mais avançado foi preservado no commit `7f52da2` na branch
`dev/living-room-blender`. Esse commit não estava na versão GitHub que originou
a fundação Godot. Não é seguro executar o atualizador de fast-forward antigo.

Foi criado um **integrador de históricos não destrutivo** que preserva o
backup, associa as duas linhas de desenvolvimento e coloca os GLB, arquivos
Blender, notas e scripts da versão local no único projeto Godot. Os assets são
preparados para inspeção, **não habilitados automaticamente na cena** sem
conferir escala, posição, material e colisão. O código original Swift/React
continua consultável pelo histórico de Git; nem todas as suas funcionalidades
foram portadas.

## Prioridades

| Etapa | Situação |
| --- | --- |
| Preservar backup local | Confirmado pelo usuário: `7f52da2` e árvore limpa |
| Preparar integração sem perda | Ferramenta criada; executar na pasta real do Mac é pendente |
| Recuperar GLBs e projetos Blender | Automatizado pelo integrador; requer os arquivos reais do Mac |
| Suavizar luz e clarear interface | Valores iniciais ajustados no projeto Godot disponível |
| Zoom e caminhada | Controles explícitos +/- e teclas 1/2 adicionados; teste de hardware pendente |
| Validar no Mac e instrumentar FPS | Pendente, com base unificada |
| Aplicar modelos avançados na sala | Pendente, depois de inspecionar os GLBs importados |
| UX macOS refinada | Pendente de revisão com a interface original Swift/React |
| Recursos web: mídia, clima, Spotify | Pendente de migração funcional e decisões individuais |
| Outros ambientes | Pendente após sala validada |
| iPad/iPhone | Adiados |

**Honestidade do estado:** sem acesso ao Finder do usuário nem ao commit local
completo, não é possível afirmar que os arquivos foram integrados no Mac ou
que as alterações visuais foram executadas no hardware. O pacote contém a
integração para execução na mesma pasta com proteção de histórico.
