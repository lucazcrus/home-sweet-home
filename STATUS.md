# Home — status e próximas tarefas

Atualizado em 11 de dezembro de 2026. Aplicativo 0.3.0, Godot 4.7.2.

O projeto é pessoal, para Lucas e Fernanda. Existe um único aplicativo ativo: Godot na raiz do repositório. A versão web foi retirada da árvore atual e permanece recuperável no histórico do Git. Não há cópias paralelas da sala ou outro projeto Godot dentro da pasta.

| Etapa | Estado | Entrega ou próximo passo |
| --- | --- | --- |
| 1. Migrar para Godot | Implementada | Casa com 13 ambientes, câmera, caminhada, edição dos 27 móveis, histórico, salvamento e exportação universal para Mac. |
| 2. Repensar e detalhar a sala | Implementada para avaliação | Sete móveis com novos modelos, materiais com trama/relevo, cortina com abertura parcial, iluminação inicial refinada e gravuras recuperadas. |
| 3. Validar nos dois Macs | Próxima | Abrir o app, avaliar aparência e controles, medir Stats na visão geral e dentro da sala, verificar salvar/reabrir e transferência de layout. |
| 4. Refinar a sala com medições reais | Pendente | Ajustar luz, sombras e materiais a partir da avaliação no Mac. Definir até onde levar microfibras, aproximação da câmera e efeitos, com orçamento de desempenho. |
| 5. Evoluir os outros ambientes | Pendente | Aplicar o padrão aprovado de modelagem, materiais e iluminação aos cômodos escolhidos, mantendo a mesma base. |
| 6. Refinar uso cotidiano nos Macs | Pendente | Revisar gestos/atalhos, ergonomia da interface e conveniência de distribuição/atualização conforme o uso. |
| iPad e iPhone | Adiada por decisão do Lucas | Retomar depois da versão para Macs; custos e distribuição serão avaliados nessa etapa. |

## O que já pode ser experimentado

Arrastar e girar móveis, mudar cores, desfazer/refazer, caminhar, alternar dia/noite, controlar a porta do escritório e abrir/fechar parcialmente a cortina da sala. O ambiente e os móveis são salvos juntos. Arquivos nativos da primeira entrega continuam compatíveis.

## Limites atuais

- Os 279 testes automatizados verificam comportamento no motor, geometria, colisões, animação e persistência. Não representam uma medição de FPS ou qualidade visual no Mac.
- A textura do tecido usa mapas de detalhe e resposta à luz; ainda não há fios individuais no sofá nem simulação física de tecido. A cortina usa deformação animada econômica.
- O resto da casa ainda usa a geometria migrada; água e iluminação indireta continuam simplificadas.
- Cada Mac salva localmente. O layout pode ser transferido por arquivo; sincronização automática não foi implementada.
- Layouts antigos armazenados apenas no navegador precisam de uma ponte de importação caso haja alterações que o Lucas queira recuperar.

## Atualização da pasta e GitHub

O Lucas autorizou enviar o código. A conexão remota desta sessão não tinha permissão de gravação, e ele escolheu atualizar e enviar pelo próprio Mac. O pacote inclui um bundle Git e um atualizador para a pasta existente. A execução no Mac e o push ficam pendentes até esse procedimento ser realizado. Não informar o GitHub ou a pasta do Finder como atualizados antes dessa confirmação.

## Critério para encerrar a próxima etapa

Confirmar no hardware real: abertura do aplicativo, enquadramento da casa, navegação e gestos, movimento/cor/undo de um móvel, cortina em posições intermediárias, salvar/reabrir, exportar/abrir no outro Mac e uma amostra de Stats na sala e na casa inteira. Usar esses dados para escolher os próximos refinamentos, sem prometer FPS antes da medição.
