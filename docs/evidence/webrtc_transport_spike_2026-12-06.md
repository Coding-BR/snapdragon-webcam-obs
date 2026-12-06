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
