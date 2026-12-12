# Spotify nos Echos reais

No **Home Sweet Home** para Mac, isole a sala, o escritório ou a cozinha e abra **Spotify Connect**. O controle envia a faixa ao Echo escolhido usando a conexão existente entre Spotify e Alexa. A casa 3D e a simulação continuam disponíveis offline. Os comandos Spotify Connect exigem internet e uma conta Premium já vinculada no app Alexa. [Spotify em dispositivos Alexa](https://support.spotify.com/br-pt/article/spotify-on-alexa-devices/) · [Spotify Connect](https://support.spotify.com/br-pt/article/spotify-connect/)

## Primeira vinculação

1. No [painel do Spotify for Developers](https://developer.spotify.com/dashboard), entre com a mesma conta e crie um app pessoal chamado **Home Sweet Home**. Selecione **Web API** se o painel pedir o tipo de integração.
2. Em **Redirect URIs**, cadastre `homesweethomespotify://callback`. Copie o **Client ID** para **Spotify Connect** no Home Sweet Home. [Cadastro de apps](https://developer.spotify.com/personal/documentation/web-api/concepts/apps) · [Endereços de retorno](https://developer.spotify.com/personal/documentation/web-api/concepts/redirect_uri)
3. Clique em **Vincular Spotify** e autorize no navegador. No painel do cômodo, selecione o Echo real pelo nome. Se ele estiver ausente, inicie o Spotify nele e clique em **Atualizar aparelhos**. Alguns aparelhos podem aparecer como restritos ou ficar indisponíveis enquanto estão inativos. [Aparelhos disponíveis via API](https://developer.spotify.com/personal/documentation/web-api/reference/get-a-users-available-devices)
4. Clique na Alexa 3D, busque pelo nome da música ou do artista e clique em **Tocar** na faixa. **Pausar** envia o comando ao aparelho selecionado no cômodo. Para pedir música por voz, fale diretamente com o Echo.

## Privacidade

O navegador faz o login na página do Spotify. A autorização usa PKCE e o app guarda os tokens no Chaves do macOS. O Client ID e as associações de aparelhos ficam nas preferências locais do app. A busca e os comandos seguem diretamente ao Spotify. O app guarda os resultados em memória enquanto o painel estiver aberto.

Em **Conta e privacidade → Desvincular conta**, o app apaga a sessão e as associações locais. Você também pode revogar a autorização em [Apps da sua conta Spotify](https://www.spotify.com/account/apps/).
