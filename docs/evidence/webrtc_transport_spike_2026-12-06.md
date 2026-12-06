# Estudo inicial de WebRTC para o transporte — 2026-12-06

## Pergunta

WebRTC pode reduzir a idade dos quadros ou sua variação no caminho PC → NX809J, comparado ao SRT/MPEG-TS atual, sem quebrar o processamento EGL no Android nem a webcam USB exclusiva do PC?

## Achados documentais

- O repositório `webrtc-sdk/android` lista o artefato Maven `io.github.webrtc-sdk:android:150.7871.09`; a release publicada em 26/11/2026 identifica a base WebRTC m150. A versão foi pesquisada como candidata, não adicionada ao projeto.
- A página do repositório marca o código de empacotamento como MIT, enquanto o POM publicado no Maven Central declara BSD-3-Clause. A implementação subjacente informa WebRTC BSD e patches Apache-2.0. Antes de redistribuir um AAR, ainda é necessário inspecionar o artefato exato, seus avisos `Licenses/` e dependências transitivas; não presumir uma única licença para todo o binário.
- A API Android `VideoFrame.TextureBuffer` pode expor tipo OES/RGB, ID da textura e matriz de transformação. Isso pode permitir ligar um quadro decodificado à cadeia EGL existente sem conversão para I420, mas o caminho efetivamente negociado pelo decoder no NX809J e a retenção/liberação do buffer precisam ser medidos no aparelho.
- WebRTC exige troca de descrição SDP e candidatos ICE por um canal de sinalização separado; a especificação não define esse canal. Para a rede local, a sinalização pode ficar no PC e no telefone, sem depender de serviço em nuvem. Descoberta multicast inspirada no LocalSend pode localizar o PC, mas não substitui a troca SDP/ICE.

Fontes primárias: [SDK Android e coordenada Maven](https://github.com/webrtc-sdk/android), [release m150.7871.09](https://github.com/webrtc-sdk/android/releases), [POM publicado e licença declarada](https://central.sonatype.com/artifact/io.github.webrtc-sdk/android), [licenças da base WebRTC](https://github.com/livekit/libwebrtc) e [API `VideoFrame.TextureBuffer` m150](https://github.com/livekit/libwebrtc/blob/m150_release/sdk/android/api/org/webrtc/VideoFrame.java). Para sinalização, veja [guia oficial de Peer Connections](https://webrtc.org/getting-started/peer-connections) e [especificação W3C WebRTC](https://www.w3.org/TR/webrtc/).

## Estado local verificado

- O agente atual do PC é PowerShell/FFmpeg e envia SRT; ele não implementa `RTCPeerConnection` nem sinalização SDP/ICE.
- Na máquina consultada, não foi encontrado `gst-launch-1.0`/`gst-inspect-1.0`; os módulos Python `aiortc` e `av` também não estão instalados. Portanto não há nesta configuração um emissor WebRTC pronto para reproduzir a mesma fonte sintética.
- A câmera externa continua no USB do PC. A prova WebRTC deve usar a fonte sintética e depois a S600L apenas pelo agente Windows; o Android permanece receptor/processador/retorno.

## Decisão provisória

Manter SRT/MPEG-TS como referência. Não adicionar a dependência WebRTC ao APK nem trocar o fluxo com base apenas em documentação: o ganho de latência, variação, perda, recuperação e custo térmico ainda não foi medido. `SPIKE-02` e `SPIKE-05` continuam abertos.

## Próxima prova necessária

Criar uma prova isolada, sem alterar o caminho SRT de produção: emissor sintético WebRTC no PC; sinalização local SDP/ICE e candidatos ICE host-only na LAN, sem servidores STUN/TURN externos; recepção no NX809J com contagem do tipo de `VideoFrame.Buffer` e cópias/conversões; composição EGL e retorno ao mesmo receptor/relógio do ensaio SRT. Comparar, sob a mesma resolução/FPS e condições de Wi‑Fi, p50/p95 de idade dos quadros, p50/p95 de variação interquadros, RTT/perdas, FPS, CPU/memória/temperatura, primeiro quadro e recuperação após interrupção. Auditar tamanho do APK e avisos de licença antes de manter qualquer dependência.

Nenhum teste no telefone foi executado neste estudo. Nenhuma caixa do checklist foi marcada.

## Auditoria da timeline SRT e ponte MediaMTX — 2026-12-06

### Limite confirmado no Media3 fixado pelo app

O app usa `androidx.media3:media3-exoplayer:1.11.1`. A implementação dessa versão de `ProgressiveMediaSource` cria `SinglePeriodTimeline` com `isDynamic=false`, inclusive quando o extrator identifica o fluxo como live. Isso corresponde ao runtime registrado: `live=true`, `dynamic=false`, `live_offset_ms` indisponível. A documentação Android diz que streams progressivos não têm uma janela live e só podem ser reproduzidos numa posição. Portanto, definir apenas `MediaItem.LiveConfiguration` não oferece uma borda móvel para o player alcançar nem corrige o atraso acumulado dessa fonte.

Fontes: [código `ProgressiveMediaSource` 1.11.1](https://github.com/androidx/media/blob/1.11.1/libraries/exoplayer/src/main/java/androidx/media3/exoplayer/source/ProgressiveMediaSource.java) e [documentação de live streaming do Media3](https://developer.android.com/media/media3/exoplayer/live-streaming).

### Candidata de prova PC→NX809J

O MediaMTX fornece uma ponte local já capaz de receber H.264 por SRT e servir o mesmo fluxo por WebRTC/WHEP. O projeto declara licença MIT para o código principal e publica binário independente para Windows. Isso permite uma comparação sem adicionar sinalização WebRTC própria ao agente: PC/FFmpeg publica SRT no MediaMTX em loopback; o NX809J lê o caminho WHEP pela LAN; o Android decodifica e entrega os quadros à composição EGL; a volta Android→PC/OBS continua no StreamPack/SRT existente. Os documentos oficiais listam H.264 para os dois caminhos e definem as URLs de publicação SRT e leitura WHEP.

Fontes: [publicação SRT](https://mediamtx.org/docs/publish/srt-clients), [leitura WebRTC/WHEP](https://mediamtx.org/docs/read/webrtc), [suporte a protocolos](https://mediamtx.org/docs/features/publish-and-read) e [licença](https://mediamtx.org/docs/misc/license).

Este desenho ainda é candidato, não uma decisão de produção. Ele acrescenta um processo local no PC e requer `streamid` de publicação no emissor SRT, sinalização WHEP e ICE no app Android, além de compatibilidade entre os buffers WebRTC e o EGL existente. O benchmark deve comparar a mesma fonte, resolução, FPS, encoder, Wi‑Fi e retorno OBS contra o SRT atual; medir primeiro quadro, idade p50/p95, variação de idade/cadência, perdas, FPS, cópias/conversões, CPU/memória/temperatura e retomada. WebRTC só substitui a entrada SRT se passar por esses critérios no NX809J e mantiver o fluxo de saída funcional.

### Execução local PC→MediaMTX→WHEP — 2026-12-06

O script `tools/mediamtx_whep_spike.ps1` baixa MediaMTX v1.22.1 do release oficial, confere o arquivo Windows AMD64 contra SHA-256 `6E089BAB90E6BC95AC1493665935C27C6F0C317DF085785F14ED704C366B80A2` e grava configuração/logs em `%LOCALAPPDATA%`. Para o ensaio, SRT e WHEP/ICE ficaram limitados a `127.0.0.1`; RTSP, RTMP, HLS, MoQ, API, métricas e gravação foram desligados. Não criou regra de Firewall.

Com `libx264`, a fonte sintética 1280×720@30 publicou MPEG-TS/H.264 por SRT com `streamid=publish:spike`, latência solicitada de 30 ms e duração de 60 s. O agente terminou com **1.799 quadros** (~30 FPS). O MediaMTX registrou a trilha H.264 online e uma sessão WHEP estabelecida por ICE UDP em loopback. O cliente WebRTC da página oficial do MediaMTX exibiu 1280×720; `getVideoPlaybackQuality()` reportou **1.379 quadros apresentados, 1 descartado e 0 corrompidos** antes do encerramento da trilha. O leitor fez tentativas enquanto o publicador ainda não estava disponível e conectou após a trilha aparecer; o cliente final precisa tratar/repetir essa condição.

O resultado confirma que a publicação SRT já usada pelo agente ficou disponível ao cliente WebRTC/WHEP. A entrada e a trilha do servidor foram identificadas como H.264; a execução não mediu conversão/transcodificação nem comparou a saída do codec. Usou somente loopback e navegador no PC: **não mediu latência/idade de quadro, Wi‑Fi, Android, EGL, processamento, OBS, CPU/térmica do telefone nem câmera física**. Portanto `SPIKE-02`, `SPIKE-04` e a decisão de transporte permanecem abertos. Nenhum arquivo de mídia foi salvo e nenhuma tarefa do plano foi marcada.

O projeto já implementa descoberta própria por UDP multicast (`239.255.42.99:39710`). LocalSend continua apenas como referência para descoberta: a API REST de transferência de arquivos não participa desse ensaio de mídia.

**Resultado desta auditoria:** nenhuma implementação WebRTC foi adicionada; SRT segue no caminho de produção, `SPIKE-02` permanece aberto e nenhuma tarefa foi marcada. O telefone não estava disponível para uma sessão dinâmica durante esta auditoria.
