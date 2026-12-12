# Aparelhos e tecidos

Selecione **Living and dining**, **Office** ou **Kitchen** em **Isolate room**. Use **Walkthrough** para se aproximar dos aparelhos. A TV e os Echos respondem ao clique na malha 3D. Os botões do cômodo oferecem os mesmos comandos pelo teclado.

- A soundbar HW-Q990H fica no rack, abaixo da TV. O subwoofer fica ao lado do rack e as duas caixas traseiras ficam no aparador atrás do sofá. A barra mede 1,232 m no modelo. [Dimensões oficiais da Samsung Brasil](https://www.samsung.com/br/audio-devices/soundbar/q990h-q-series-soundbar-subwoofer-rear-speaker-black-hw-q990h-zd/)
- Os dois Echos esféricos ficam no rack da sala e na mesa em L do escritório. O Echo com tela fica na bancada da cozinha. A interface do visor é uma composição local feita para esta cena, e a carcaça segue a imagem fornecida. [Dimensões oficiais do Echo Dot](https://www.amazon.com.br/Echo-Dot-5%C2%AA-gera%C3%A7%C3%A3o-Cor-Preta/dp/B09B8VGCR8)
- Clique na TV para ligar a tela, as ondas da soundbar e uma trilha instrumental original em loop. Outro clique interrompe a trilha. Cada Echo responde ao clique com uma frase gravada em português do Brasil. As ondas acompanham a duração da resposta e a trilha baixa de volume enquanto um Echo fala. Com movimento reduzido ativo, a indicação fica estática.
- Os quatro arquivos de áudio vêm com o app. A reprodução usa a saída de som selecionada no macOS e funciona offline. As respostas são fixas por cômodo e acionadas pelo clique.
- A trama, o relevo e a rugosidade dos tecidos reagem à iluminação da cena. Um clique no tecido de um móvel editável deforma apenas o trecho ao redor do ponto de contato, que volta à forma original em menos de um segundo.

O [arquivo editável do Blender](../../assets/blender/media-devices.blend) inclui os cinco modelos e os mapas PBR embutidos. Para exportar as alterações salvas no Blender:

```sh
sh tools/media/build.sh --from-blend
npm run build:mac
```

Para regenerar os arquivos de áudio, rode `python3 tools/media/audio.py` em um Mac com a voz Luciana instalada. O script gera a trilha e grava as três frases localmente.

Para reproduzir música em um aparelho real, veja o [Spotify nos Echos reais](spotify.md).
