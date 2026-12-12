# Home — estado do projeto

Atualizado em 12 de dezembro de 2026. **Fonte atual: 0.11.0.** Um único projeto Godot na raiz, para uso pessoal nos Macs de Lucas e Fernanda. iPad e iPhone continuam adiados.

## Esta rodada — tarefas 1 e 3

| Frente | Entrega | Situação |
| --- | --- | --- |
| 1 · Publicação | Corrigida a ordem dos argumentos do `lipo`, que interrompia a checagem final do aplicativo universal; teste de regressão protege assinatura, arquitetura e pacote anterior | Correção pronta; gravação no GitHub ainda recusada pela conexão |
| 3 · Clima | Clear, Cloudy e Rain em Room settings, independentes de Day/Evening/Night; transição de luz e chuva limitada às três áreas abertas | Implementado e verificado no Godot |
| 3 · Vegetação | Brisa discreta em quatro conjuntos externos, com raízes fixas e materiais preservados | Implementado; Quiet mantém plantas estáticas |
| 3 · Interações | Porta do box, gaveta inferior e torneira do banheiro principal respondem ao clique | Implementado, com animação, colisão, histórico e salvamento |
| Continuidade | Layouts antigos recebem os estados padrão; importação considera a posição futura dos móveis antes de aceitar portas/gavetas | Verificado, sem mudança da versão do formato |
| Medição nos Macs | O gravador local existente registra também o clima da amostra | Lucas escolheu medir depois; não bloqueia esta entrega |

### Como usar

**Room settings → Weather** escolhe Clear, Cloudy ou Rain. Clear mantém a iluminação revisada anterior. Os outros modos suavizam o sol, ajustam céu e luz das janelas e preservam as escolhas manuais das luminárias. O clima é uma escolha visual local, sem serviço meteorológico ou localização.

No banheiro principal, clique na folha do box, na frente da gaveta inferior ou na torneira. A porta começa aberta, a gaveta fechada e a água desligada. A gaveta abre 30 cm e mostra seu interior modelado. Porta e gaveta movem seus colisores junto com a geometria, aceitam reversão e param se um móvel ou a pessoa estiver no caminho. O fluxo da torneira fica dentro da cuba, com duas pequenas ondulações; não é uma simulação de fluidos nem reproduz áudio.

Clima e estados dos três objetos acompanham o layout e Cmd + Z / Cmd + Shift + Z. Uma restauração obstruída preserva o estado anterior e a ação de histórico. Importar um arquivo inválido ou um layout que coloque móveis no percurso de um desses objetos não altera parcialmente a casa.

## Custo dos efeitos

| Perfil | Escala do 3D | Limite em primeiro plano | Gotas, no máximo | Vegetação | Reflexo ativo |
| --- | ---: | ---: | ---: | --- | --- |
| Detailed | 100% | 60 FPS | 600 | Brisa, até 30 atualizações de fase/s | até 640 px / 15 atualizações/s |
| Balanced | 85% | 60 FPS | 400 | Brisa, até 30 atualizações de fase/s | até 480 px / 12 atualizações/s |
| Quiet | 75% | 30 FPS | 160 | Estática | até 320 px / 8 atualizações/s |

A UI mantém sua resolução. Chuva usa três lotes compartilhados, sem objetos físicos por gota; Clear/Cloudy não desenham gotas. Somente pátio/piscina, jardim de inverno e jardim frontal recebem chuva, mesmo quando a cobertura está escondida na vista da planta. A vegetação usa os vértices dos modelos existentes e preserva cores, mapas e sombras; o deslocamento máximo é 18 mm.

Água, chuva e brisa param de avançar em segundo plano. Ambientes ocultos suspendem seus efeitos. Os quatro espelhos continuam compartilhando um buffer: movimento potencialmente dentro da câmera refletida pode atualizar a imagem nos limites do perfil. Essa verificação de volume é conservadora e não é oclusão completa por paredes.

Esses são **limites de recursos e configurações**, não medições de FPS, temperatura ou consumo dos Macs. O registro de 30 segundos continua local, sem envio automático. A calibração específica dos Macs fica para quando Lucas compartilhar a amostra.

## Verificação e entrega

O gate completo passou **3.056 verificações em 32 suítes**, mais **70 repetições da cortina com quadros lentos**, sem falhas nem erros registrados pela engine. Os testes do atualizador passaram **14/14**, e os do pacote **7/7**. A conferência inclui cliques reais, alterações de clima, preservação de materiais, volumes de chuva, pausas, reflexos, colisões e importações com móveis em posições diferentes.

As capturas foram feitas no aplicativo Godot real, com Forward+ e Compatibility por software. Elas mostram os estados inspecionados; não são benchmarks de Metal ou dos Macs. [Capturas e limites](docs/environment/README.md) · [Evidência de validação e pacote](docs/VALIDATION.md).

## GitHub e atualização do mesmo app

O `main` remoto foi confirmado em **e782c572206a28252aada313b2140e13e1a5b35f**, a fonte 0.10. A execução [48991619894](https://github.com/lucazcrus/home-sweet-home/actions/runs/48991619894) passou o gate completo no macOS, a validação do plist, a exportação, a inicialização do pacote e a assinatura. A checagem seguinte falhou porque o caminho do executável vinha depois de `lipo -verify_arch`. O commit local **0495937** corrige a ordem mantendo as verificações reais.

Uma gravação real de arquivo pela conexão do GitHub retornou **403 — Resource not accessible by integration**. O navegador disponível também não tinha uma sessão autenticada. A release publicada observada permanece **v0.4.1**; corrigir o código ou gerar o ZIP não publica uma nova release nem atualiza o app instalado.

A entrega incremental usa a mesma pasta `home-sweet-home` e o acesso Git já configurado no Mac. O aplicativo e seu instalador preservam `work.lucascruz.home`, o ícone, o caminho instalado e os layouts. O agente consulta releases a cada seis horas e substitui o app quando fechado. A pasta do Finder e os aplicativos dos Macs não são diretamente acessíveis nesta sessão.

## O que falta

1. **Concluir publicação e aceitação nos Macs:** enviar esta fonte, obter o novo CI/release e confirmar a atualização no app existente. Revisão de Metal/Retina, trackpad, desempenho e aquecimento aguarda o uso local combinado.
2. **Mídia real:** TV/soundbar ainda representam o estado visualmente; reprodução de áudio/vídeo/Spotify permanece separada.
3. **Próximo acabamento:** calibrar materiais e luz a partir dos Macs e das referências; ampliar interações para outras portas/gavetas. Poças, respingos, clima externo ao vivo e fios individuais de tecido não estão nesta entrega.
4. **Compartilhamento e acessibilidade:** sincronização automática de layouts e navegação completa por teclado/tecnologia assistiva. Importação/exportação manual já existe.
5. **iPad/iPhone:** retomar depois de consolidar os Macs.
