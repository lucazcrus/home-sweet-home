# Home — chuva limitada às áreas abertas

O controlador `HomeWeather`, em [`scripts/world/home_weather.gd`](../scripts/world/home_weather.gd), acrescenta chuva visual ao pátio/piscina, ao jardim de inverno e ao jardim frontal. Ele recebe a escolha local de clima da aplicação; não consulta serviços meteorológicos, não usa localização e não reproduz áudio.

Este documento cobre o efeito de chuva. A atmosfera do céu e da iluminação, os controles da interface, o histórico e a persistência pertencem às respectivas camadas da aplicação.

## Implantação na casa existente

As posições usam as coordenadas do Godot em metros: X e Z formam a planta, Y representa altura. Os volumes ficam dentro dos limites de ambientes declarados em `data/home_source.json` e preservam margens em relação às paredes, vidros, testeiras e coberturas.

| Volume | Intervalo X | Intervalo Z | Intervalo Y | Motivo dos limites |
| --- | --- | --- | --- | --- |
| Pátio e piscina | 0,36–5,32 | 3,94–8,84 | 0,12–5,20 | Evita as testeiras das alas posterior e da cozinha, além da cobertura da circulação |
| Jardim de inverno | 7,03–9,58 | 4,80–7,53 | 0,30–4,80 | Mantém margem para os vidros, vergas e parede de pedra; começa acima dos seixos |
| Jardim frontal | 0,25–9,75 | 20,55–25,15 | 0,12–5,60 | Começa depois da garagem coberta e do pórtico alto; fica sobre o contexto frontal existente |

A inspeção inclui a projeção dos triângulos dos modelos importados de cobertura. O `patio-roof.glb` tem uma caixa que envolve o pátio inteiro, mas seus triângulos formam o perímetro: comparar apenas essa caixa daria uma falsa interseção. Os testes usam os triângulos reais para essa verificação.

Nenhum volume cruza os ambientes internos ou a garagem. Esconder paredes e telhados para observar a planta não muda os volumes, portanto o corte visual não faz chover dentro da casa. A configuração omite um volume se os limites do seu ambiente de origem deixarem de contê-lo.

O jardim frontal continua visível a partir da sala e da garagem. Pátio/piscina acompanham cozinha, suíte e banheiro; jardim de inverno acompanha escritório, hóspedes e circulação. Os lavabos isolados não mantêm uma chuva invisível processando ao fundo. Essas relações usam `HomeWorld.is_room_present`, com o mesmo caso explícito do jardim frontal que o mundo mantém para a janela alta da sala.

## Geometria e custo delimitados

São três `MultiMeshInstance3D`, cada um com uma única superfície. Todos reutilizam a mesma pequena malha de quatro triângulos: dois planos cruzados, com 8 mm de largura e 15 cm de comprimento antes da variação do shader. Não existe um nó, corpo físico, luz ou emissor de partículas por gota.

| Perfil | Pátio/piscina | Jardim de inverno | Jardim frontal | Máximo visível |
| --- | ---: | ---: | ---: | ---: |
| Detailed | 250 | 100 | 250 | **600** |
| Balanced | 160 | 80 | 160 | **400** |
| Quiet | 64 | 32 | 64 | **160** |

O custo de geometria corresponde, no máximo, a 2.400, 1.600 ou 640 triângulos de chuva por vista, respectivamente. São até três lotes de desenho por vista; uma câmera de espelho pode desenhar os lotes presentes em seu próprio campo. Essas contagens são limites de recursos, sem equivalência a FPS.

Os 600 lugares de instância são alocados uma vez. A configuração envia um único buffer de transformações e dados por região; depois, o perfil altera apenas a quantidade visível. Pontos determinísticos bem distribuídos fazem com que a seleção menor do Quiet ainda cubra todo o volume, sem concentrar a chuva em um canto.

O shader [`rainfall.gdshader`](../scripts/world/rainfall.gdshader) usa a fase recebida do controlador para calcular a queda. Não usa `TIME`, simulação de partículas, atualização individual de transformações, textura de cena ou leitura de pixels. Há uma leve deriva horizontal, limitada pelas margens dos pontos. As gotas não projetam sombras nem participam de GI, mantêm o teste normal de profundidade e recebem a iluminação da cena sem emitir luz própria.

O efeito não modifica os materiais dos pisos. Superfícies molhadas, respingos, poças e colisão individual de gotas com folhas ou objetos ficam fora desta implementação.

## Ciclo de atividade

- **Clear e Overcast:** removem imediatamente as gotas visíveis e interrompem o processamento do controlador.
- **Rain:** pode entrar suavemente em aproximadamente 0,6 segundo; `immediate=true` aplica a força final e os limites dinâmicos na mesma chamada.
- **Troca de perfil:** mantém a fase e os buffers, alterando a contagem visível.
- **Troca de ambiente:** conserva apenas as regiões presentes naquele ambiente e em suas janelas. Sem região exterior visível, o processamento para.
- **Segundo plano:** congela a imagem e a fase, sem continuar pedindo atualizações dos espelhos. Ao retornar, a chuva parte da mesma fase; o tempo fora do app não vira um salto na animação.

A fase usa um período comum de 256 segundos. As velocidades têm incrementos de um quarto de ciclo, de modo que a passagem pelo limite não muda a posição das gotas. Essa volta periódica também evita perda de precisão em sessões longas.

## Integração

`configure(world)` cria ou substitui os mesmos três lotes. A aplicação chama `set_weather(mode, immediate)`, `set_quality(profile)`, `set_app_active(active)` e `set_room(id)` quando esses estados mudam. Modos ou perfis desconhecidos são recusados sem alterar o estado anterior.

`get_weather()`, `get_quality()`, `is_active()` e `get_state()` permitem consultar o estado atual. `get_dynamic_bounds()` devolve somente as caixas globais dos volumes visíveis enquanto há chuva em movimento. Esse retorno permite que os espelhos considerem a chuva quando uma dessas áreas está efetivamente no reflexo, sem impor renderização contínua a todos os espelhos.

## Evidência e limites

[`tests/test_weather.gd`](../tests/test_weather.gd) passou **83 verificações** no Godot real em modo headless. A suíte verifica a planta e as coberturas reais, todos os contextos dos 13 ambientes, os orçamentos dos três perfis, geometria compartilhada, retomada de fase, pausa, ausência de nós por gota, visibilidade dos volumes e recusa de valores inválidos.

O renderer Dummy do modo headless não fornece os buffers de instâncias da GPU. Por isso, a distribuição dos pontos é verificada no mesmo gerador determinístico que produz o buffer enviado ao `MultiMesh`, sem apresentar o retorno vazio do Dummy como prova de posições renderizadas. Capturas da aplicação e avaliação nativa de aparência/desempenho permanecem verificações distintas.

Referências de API: [Godot 4.7 — MultiMesh](https://docs.godotengine.org/en/4.7/classes/class_multimesh.html) e [RenderingServer — formato do buffer de instâncias](https://docs.godotengine.org/en/4.7/classes/class_renderingserver.html#class-renderingserver-method-multimesh-set-buffer).
