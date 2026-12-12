# Revisão técnica do Home Sweet Home

## Quarto de hóspedes

O app carrega a cama e o criado-mudo aprovados como um GLB com materiais PBR incorporados. A posição, a rotação e a identificação dos móveis continuam vindo do projeto. As versões personalizadas em tamanho ou acabamento usam o modelo editável de reserva. No Walkthrough, a janela do quarto mostra o jardim de inverno. A vista 3D isolada mantém o recorte em volta do quarto.

## Correções verificadas

| Área | Correção |
| --- | --- |
| Geometria | Eliminamos sobreposições exatas em pisos, lajes, forros e na verga do pátio da cozinha. O visualizador aplica a mesma correção a peças originais de projetos antigos. Os vãos e os limites dos ambientes foram preservados. |
| Materiais e sombra | Vidro, água e superfícies de efeito saem do passe de oclusão ambiente. Os móveis apoiados no piso usam a altura real da laje. |
| Renderização | A cena parada suspende os pedidos de quadros. Navegação, mudanças de iluminação e animações visíveis retomam o ciclo. Durante movimento, a resolução reage mais cedo a quadros lentos e as reflexões distantes da piscina são atualizadas com menor frequência. A imagem volta à resolução de repouso ao parar. |
| Assets | A remoção de carga duplicada dos GLBs da sala, dos dois quartos e do jardim de inverno economizou 6,16 MB. A geometria e as texturas vistas pelo Three.js foram verificadas após a compactação. |
| Projetos | A leitura valida o JSON antes de montar a cena. O salvamento guarda o projeto completo, incluindo alterações na arquitetura e móveis removidos. Se um arquivo salvo estiver ilegível, o app abre a casa padrão e oferece exportar outra cópia. A falha de inicialização do 3D passa a ter uma mensagem própria. |

## Medição no Mac

Executamos duas órbitas de oito segundos por versão, na vista 3D geral com luz diurna e clima fixo para a comparação. A janela WebKit tinha 1.280 × 800 pontos e escala 2×. A versão inicial já incluía o quarto. A medição de repouso ocorreu no quarto isolado em Walkthrough, após a estabilização.

| Métrica | Primeira versão instalada | Versão revisada |
| --- | ---: | ---: |
| FPS médio durante a órbita | 48,6–51,9 | 55,9–56,3 |
| p95 do intervalo entre quadros | 28–29 ms | 25–26 ms |
| CPU do compositor por quadro | 9,0–9,1 ms | 7,2–7,3 ms |
| Chamadas de desenho por quadro | 720–729 | 638–639 |
| Chamadas de animação em 1,1 s de repouso | 62–66 | 0 |

O teclado retomou o ciclo de renderização após o repouso. O número de FPS caracteriza essa órbita no mesmo Mac. Outras resoluções, enquadramentos e condições meteorológicas precisam de medições próprias. A compilação macOS, a verificação do modelo e os 83 testes JavaScript passaram. O teste Swift de OAuth passou separadamente com SDK 26.5.

## Segunda rodada de correções

- A cobertura alta, as testeiras e vigas da garagem, o pórtico, os rufos e a moldura de pedra da fachada tiveram suas faces coincidentes corrigidas. Os testes comparam o envelope antes e depois e verificam que o vão do vidro continua livre. A correção também vale para as peças originais de arquivos salvos anteriormente.
- A tela de abertura permanece até a primeira composição da casa com os modelos locais da vista inicial. A fila abre no máximo dois GLBs por vez. Um arquivo ausente ou inválido usa seu modelo de reserva, quando disponível. O ambiente noturno é criado ao entrar no modo noturno, e detalhes de outros enquadramentos carregam ao entrar neles.
- A geração das texturas procedurais reaproveita as amostras de ruído periódico. A comparação de SHA-256 verificou os mesmos bytes nos 24 mapas de cor e relevo.
- Antes de carregar outro projeto, fechar a janela ou sair pelo menu, o Mac apresenta **Save**, **Discard Changes** e **Cancel** quando há edições. O app aguarda o resultado da gravação. No navegador, o fluxo também protege a troca de projeto e o aviso ao sair da página usa o diálogo do navegador.

A comparação da abertura foi feita em cópias temporárias no WebKit do mesmo Mac, com janela de 1.280 × 800 pontos, escala 2× e rede externa bloqueada. Em duas execuções visíveis por versão, o primeiro quadro com todos os detalhes da vista inicial passou de **5,73–6,34 s** para **4,43–4,51 s**. A tela de abertura saiu em **4,45–4,53 s**. A versão anterior já apresentava uma casa parcial em cerca de 4,32 s. O pico de leituras simultâneas de GLBs caiu de sete para duas.

Na compilação instalada, conferi a vista frontal e os três avisos nativos usando uma edição temporária. Cancelar manteve a edição aberta ao tentar fechar a janela, sair e abrir outro arquivo. Descartar encerrou a sessão de teste, e a reabertura voltou ao projeto salvo. O fluxo de confirmação após a gravação foi coberto pela suíte de 89 testes.

## Oportunidades em aberto

1. **Distinguir credencial de sessão ativa no Spotify.** O Client ID pode continuar salvo quando a credencial no Chaves estiver indisponível. Vale mostrar o estado da sessão e oferecer reconexão no mesmo painel. [SpotifyConnect.swift](../tools/macos/SpotifyConnect.swift)
2. **Automatizar o teste nativo.** Adicionar uma verificação recorrente no WebKit para abrir, navegar, salvar e reabrir um projeto com serviços simulados. A suíte JavaScript cobre regras e geometria. O build nativo e o teste de OAuth são verificações separadas. [package.json](../package.json) · [tests/macos](../tests/macos)
