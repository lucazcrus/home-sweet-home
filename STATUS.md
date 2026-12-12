# Home — estado do projeto

Atualizado em 11 de dezembro de 2026. Um único projeto Godot na raiz do repositório, para uso pessoal nos Macs de Lucas e Fernanda. iPad e iPhone continuam adiados.

## Base consolidada

O trabalho local avançado foi preservado no commit `7f52da2` e integrado ao Godot. O push confirmado pelo usuário chegou a `f285895`, que foi recuperado e conferido no repositório de trabalho. A reconciliação de históricos está concluída. Não é necessário executar novamente os antigos integradores ou substituir o código-fonte por uma pasta de aplicativo.

O projeto ativo está em `project.godot`. Assets e estudos originais permanecem preservados; o histórico guarda o código React/Swift anterior. Preservar esses arquivos não equivale a ter migrado todas as funcionalidades.

## Etapa atual — experiência e sala

| Tarefa | Estado e evidência |
| --- | --- |
| Consolidar a base Godot com o trabalho do Mac | Concluída na base `f285895`; histórico e fontes preservados |
| Tela cheia e preferência da janela | Implementadas: fullscreen normal, atalho e restauração; integração com Spaces no Mac ainda requer observação |
| Zoom, pan, órbita e caminhada | Corrigidos e cobertos por eventos reais da engine, incluindo o app completo; trackpad físico ainda precisa ser experimentado |
| Separar navegação e edição | Explore/Edit explícitos; navegar sobre móveis não altera o layout; entrar em Walk encerra a edição |
| UI e revisão de UX | Controles agrupados, inspetor contextual, popovers, ajuda, visualização limpa e diagnósticos opcionais; decisões em `docs/UX.md` |
| Modelos mais detalhados da sala | Seis GLBs preparados do original revisado, sete instâncias; 245.840 triângulos e 35 superfícies |
| Materiais e cor independente | Mapas PBR preservados, tecido refinado, mipmaps no import e tint por objeto; pelinhos individuais ainda não são simulados |
| Luz mais suave | Nova composição Day/Evening/Night, preenchimento de janela, sombras conservadas no corte e reflexos em cache; aparência final depende da revisão no Mac |
| Cortina animada | Prévia, confirmação, cancelamento e histórico preservados; luz local acompanha a abertura |
| Atualização do mesmo app no Dock | Bootstrap, LaunchAgent e substituição no caminho existente implementados; testes de falha/rollback e verificação do pacote |
| Empacotamento e publicação | Pipeline reforçada para bloquear erros de import/script e verificar o PCK exportado; publicação depende de sucesso do workflow |

## Validação

O gate `tools/validate-godot.sh` passou: importação, oito suítes no Godot real e startup, com **554 verificações e nenhuma falha**. Também passaram 14 testes do atualizador, 6 de empacotamento e a execução do PCK exportado. O relatório está em [`docs/VALIDATION.md`](docs/VALIDATION.md). As suítes cobrem geometria, colisões, input, HUD, histórico, cortina, materiais, iluminação e persistência. Testes específicos do atualizador cobrem integridade, versão, processo aberto, rollback, recuperação, locks e registro idempotente. O export verifica também o aplicativo empacotado, separado dos arquivos-fonte.

Capturas reais do Godot em Compatibility com renderização de software foram usadas para revisar a interface e os materiais. São evidência da cena executada, não benchmark de Apple GPU. Capturas adicionais em Forward+ por software, incluindo 1440 × 900 com o inspetor aberto, confirmaram a cena nesse renderer; elas também não representam validação no Mac. O alvo é 60 FPS, sem promessa de taxa medida antes de testar os Macs.

O app usa assinatura ad hoc, sem notarização Apple. Um build antigo sem atualizador precisa receber e abrir a versão nova uma vez. Uma release publicada ou um bootstrap agendado não comprovam que o app do usuário já foi atualizado.

## Próximas tarefas

1. **Aceitação nos Macs:** verificar o novo build, fullscreen, trackpad/mouse, navegação, luz, consumo e primeira atualização automática. Usar F3 para identificar renderer e desempenho observado.
2. **Acabamento da sala:** aproximar a arquitetura, os vãos, cortina, acabamentos fixos e acessórios do nível desejado no vídeo; ajustar a luz a partir da captura em Metal. O atual conjunto de móveis é a primeira etapa visual.
3. **Desempenho medido:** identificar custo real em fullscreen/Retina e definir ajustes de resolução, sombras e detalhes por evidência. LODs e reflexos em cache já limitam trabalho, mas não substituem profiling.
4. **Demais ambientes:** revisar e habilitar progressivamente os assets recuperados de cozinha, escritório, quartos, jardim e garagem, preservando a mesma casa e seus IDs.
5. **Recursos interativos adicionais:** reconstruir mídia, Spotify, clima e outros recursos do projeto anterior conforme prioridade; ainda não estão todos no Godot.
6. **Compartilhamento e acessibilidade:** hoje há exportação/importação de layout entre Macs; sincronização automática e acesso completo por teclado/tecnologia assistiva são trabalhos separados.
7. **iPad/iPhone:** retomada futura, após consolidar a experiência nos Macs.

O repositório de trabalho desta sessão está atualizado pelas alterações acima. A pasta do Finder e o aplicativo no Mac não são acessíveis diretamente nesta sessão; seu estado só pode ser confirmado por execução ou retorno do usuário. O histórico Git e as releases registram a entrega do código e do executável, respectivamente.
