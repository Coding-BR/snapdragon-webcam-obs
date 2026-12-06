# Latência física da S600L pelo NX809J — 2026-12-06

## Configuração

- EMEET S600L ligada por USB somente ao PC; o smartphone não recebeu webcam por USB.
- Captura DirectShow negociada em MJPEG, 1280×720 a 30 FPS, rotação do PC em 0°.
- PC e NX809J na mesma LAN; o Android reportou frequência Wi‑Fi de 2462 MHz (canal 11, banda de 2,4 GHz).
- Snapdragon Webcam Lab 0.9.7 (`versionCode=25`, API 36), SRT com 30 ms por perna.
- Uma marca temporária de 16 bits foi sobreposta no PC após a decodificação DirectShow. O receptor no PC leu somente o recorte da marca em memória; não salvou imagens, vídeo ou áudio.

## Método

O PC associa o ID de cada quadro à leitura do relógio monotônico no filtro `showinfo` e correlaciona o mesmo ID ao receber o retorno H.264 do telefone. O intervalo medido começa após DirectShow e inclui captura/codificação restante no PC, as duas pernas SRT, decodificação e composição EGL no Android, codificação H.264 e decodificação do retorno no PC. Não inclui exposição do sensor nem o tempo da câmera antes do quadro aparecer no filtro DirectShow.

O harness espera o app confirmar entrada/saída SRT e o primeiro quadro retornar. A janela de desempenho de 30 s começa nesse primeiro retorno; a espera de inicialização é registrada separadamente. O receptor descarta os dados de imagem depois de ler a marca. Só CSV e diagnósticos locais foram escritos em `%TEMP%`.

## Resultado

- Primeira imagem retornada: **6,6 s** após iniciar o app.
- Retorno: **914 IDs de quadro pareados**, 915 quadros decodificados em 30,41 s de PTS (**30,05 FPS**); resolução 1280×720.
- Idade pós-DirectShow, janela completa: p50 **297,3 ms**, p95 **328,0 ms**, máximo 415,3 ms (n=914).
- Janela estável 8–24 s: p50 **302,9 ms**, p95 **326,0 ms** (n=479).
- Diagnóstico Android: `player_buffered_duration` p50/p95 **127/207 ms**; LoadControl **115/119 ms**.
- Nenhum erro fatal de player, saída SRT ou receptor FFmpeg. A saída permaneceu em ~30 FPS.

## Interpretação e próximo passo

A meta MVP p95 ≤250 ms não foi atingida. O fluxo sustentado chegou a ~30 FPS sem erro fatal, então este ensaio não mostra saturação de largura de banda; ele também não mede a capacidade máxima da LAN nem isola jitter/perda. O telefone estava em 2,4 GHz, que deve ser comparado com 5 GHz se a rede oferecer essa opção.

O transporte de mídia já usa Wi‑Fi/SRT. LocalSend define descoberta UDP multicast e transferência de arquivos por uma API REST HTTP(S), com preparação de sessão e envio binário; isso pode inspirar uma etapa separada de descoberta automática, mas não substitui um transporte contínuo de áudio/vídeo. Manter SRT como referência até a comparação dinâmica do `SPIKE-02` (WebRTC ou uma ingestão com descarte de quadros antigos) medir latência, estabilidade, recursos e recuperação.

Referências do protocolo LocalSend: [especificação atual](https://github.com/localsend/protocol/blob/main/README.md) e [protocolo v1](https://github.com/localsend/protocol/blob/main/v1.md).

O resultado não conclui `SPIKE-04`: latência permanece acima da meta, áudio sincronizado e estabilidade longa ainda não foram validados. Evidências brutas continuam locais em `%TEMP%`; nenhuma imagem foi adicionada ao repositório.

## Análise complementar do início

Os eventos Android foram correlacionados usando o relógio de parede registrado pelo app. A partir de `open_begin` da entrada SRT: caller conectado em **25 ms**, primeiro pacote MPEG-TS em **105 ms**, primeiro quadro decodificado em **160 ms**, player reproduzindo em **175 ms** e primeiro envio à superfície do encoder/retorno aberto em **233 ms** (`output_start_returned` em **241 ms**). O decoder selecionado foi `c2.qti.avc.decoder`; o Android reportou que o modo low-latency não é suportado por esse decoder.

Isso descarta a negociação inicial da conexão SRT como explicação dos **6,6 s** até o primeiro retorno, mas ainda não identifica a causa completa. `encoder_surface_frame_submitted` confirma que o app desenhou um quadro na superfície do encoder; não confirma quando o MediaCodec produziu o primeiro access unit H.264 nem quando esse pacote chegou ao PC. Essa medição de saída codificada ainda falta. A captura teve fluxo sustentado, sem erro fatal e a ~30 FPS, mas não mediu throughput máximo nem excluiu jitter/perda; `iperf3` não estava instalado no PC nem disponível no shell do telefone. Próxima investigação: registrar o primeiro buffer codificado no Android e o primeiro pacote de vídeo no PC com timestamps comparáveis, mantendo a mesma topologia antes de trocar transporte.
