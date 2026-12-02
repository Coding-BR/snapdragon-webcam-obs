# Arquitetura do produto

## Fluxo confirmado

```mermaid
flowchart LR
  CAM[EMEET S600L] -->|USB UVC + UAC; HID de luz se confirmado| PC[Agente Windows]
  PC -->|vídeo/áudio pela rede local| PHONE[REDMAGIC: decoder + processamento]
  PHONE -->|vídeo processado e áudio sincronizado| OBS[PC: OBS Studio]
```

A webcam externa conecta somente ao PC. O agente Windows enumera e captura a câmera, controla UVC/HID quando disponível e captura áudio UAC. O telefone recebe o fluxo pela rede local, faz o processamento e envia a saída de volta para o PC/OBS. O app Android não abre Camera2 e não enumera a webcam por USB. O modo sem IA deve funcionar.

## Decisões e itens ainda abertos

| Decisão | Estado | Nota |
| --- | --- | --- |
| Onde a webcam conecta | Confirmado | USB do PC, nunca do telefone. |
| Onde ocorre o processamento | Confirmado | REDMAGIC recebe dados do PC e processa localmente. |
| Privacidade | Confirmado | Fluxo local; sem upload para nuvem como requisito de execução. |
| Captura no Windows | CLI candidato implementado | `tools/pc_agent.ps1` usa FFmpeg/DirectShow, calcula IDs locais a partir do moniker e oculta o identificador bruto ao listar fontes. A fonte sintética foi exercitada em SRT loopback; captura/formato físico e escolha final da API aguardam M1 e a S600L. |
| Entrada de vídeo no Android | Recepção sintética observada; transporte ainda candidato | `srtdroid 1.10.1` caller/listener, consumido por Media3. No NX809J/API 36 foram observados handshake, pacotes MPEG-TS, vídeo 1280×720, reprodução e quadros na ponte `SurfaceTexture`. Prévia visual, latência, reconexão e comparação com WebRTC seguem pendentes. |
| Saída Android → OBS | Sonda de runtime parcial | StreamPack `3.2.1` recebe a superfície EGL de identidade e publica vídeo SRT/MPEG-TS como caller. O app registrou `output_open=true`/`output_streaming=true`; uma entrada OBS temporária foi relatada ativa/visível. A cena foi removida pela limpeza antes do fim da fonte sintética, portanto ainda faltam sessão sustentada, confirmação de resolução/timestamps no OBS, áudio e recuperação de rede. |
| Áudio | Em avaliação | Preferir áudio UAC capturado pelo PC; provar transporte e sincronismo ou manter áudio no PC com compensação. |
| Interface Windows | CLI PowerShell inicial | `doctor`, `devices`, `formats`, `synthetic` e `camera`; executa localmente, mostra o estado no terminal e não muda o Firewall. Uma UI gráfica continua fora do MVP inicial até o fluxo M1 ser comprovado. |

## Risco de transporte conhecido

Não assumir que SRT é bidirecional no mesmo aplicativo Android. `srtdroid` expõe socket de baixo nível com `bind/listen/accept`, além de `connect`, `send` e `recv`, então a perna PC → Android pode testar o telefone como listener e o PC como caller. Isso evita abrir um listener SRT no Windows para essa perna, mas ainda não foi testado no aparelho. O código Android e o gerador sintético suportam os dois papéis como candidatos.

A implementação liga `Media3 decoder Surface → SurfaceTexture/OES → EGL/GLES identity pass → Surface do encoder StreamPack → SRT caller`. A prévia visual é outra superfície EGL; o timestamp do decoder é aplicado somente à superfície de encode e os buffers de vértice/textura são reutilizados. A entrada sintética PC → NX809J já demonstrou handshake, recepção e quadros chegando à ponte `SurfaceTexture`; a imagem visível da prévia e a saída Android → PC/OBS ainda não foram confirmadas. StreamPack aceita fontes Surface; RootEncoder não oferece recepção SRT/listener segundo seu mantenedor e não é candidato para a entrada Android.

Hipótese de implementação a medir: SRT/MPEG-TS nas duas pernas. WebRTC continua como alternativa para comparação, não como decisão descartada. A decisão precisa incluir latência ponta a ponta, uso de CPU, cópias, áudio, reconexão, dependências e licenças.

## Comparativo documental de transporte (ainda sem medição)

- **SRT direto** — `srtdroid` fornece socket SRT Android e já está integrado como candidato de entrada; StreamPack fornece candidato de saída SRT pela superfície EGL. O OBS documenta SRT em Media Source com formato MPEG-TS e modo listener. Para a rede local atual, isso evita adicionar servidor de mídia e sinalização. A implementação ainda precisa ser exercitada de ponta a ponta.
- **WebRTC/WHIP** — A documentação do OBS apresenta WHIP como publicação do OBS para um endpoint/serviço WHIP, com URL e bearer token; isso não corresponde a uma fonte WebRTC local nativa na cena do OBS. Para PC → Android e retorno Android → OBS, seria necessário implementar negociação e sinalização e adicionar um receptor compatível no OBS ou um relay. MediaMTX documenta WebRTC e SRT, mas sua inclusão acrescentaria um processo local, configuração e portas de serviço.
- **Direção provisória** — Priorizar o teste SRT direto por já corresponder às interfaces do app e do OBS. Manter WebRTC como alternativa se a medição no aparelho não atingir as metas de latência/reconexão. Essa é uma inferência de integração a partir das documentações; ainda não é uma decisão M1 nem substitui medições de latência, CPU, cópias, áudio e reconexão.
- **Android e rede local** — O app compila com SDK 37, mas atualmente aponta `targetSdk 35`; as proteções de rede local do Android 17/API 37 são obrigatórias para apps que também apontam target 37 ou superior. Antes de elevar o target, declarar e solicitar `ACCESS_LOCAL_NETWORK` em runtime e validar negação/revogação. Para target abaixo de 37, a documentação atual indica concessão implícita temporária; não adicionar a permissão antes da mudança de target.

## Contratos de dados

O frame que sai do agente deve transportar timestamp monotônico, dimensão, FPS/modo negociado, codec/formato e metadados de cor. O pipeline Android deve preservar timestamp, orientação e faixa, descartar quadros atrasados e limitar filas a 2–3 quadros. A saída leva timestamps compatíveis com o áudio e informa codec, resolução, FPS e bitrate efetivos.

## Fronteira dos componentes

- **Agente Windows:** captura UVC, controles UVC, HID de luz documentada, áudio UAC, descoberta/configuração local, envio ao telefone, diagnósticos e fonte sintética.
- **Aplicativo Android:** receiver de rede, decoder, frame pipeline, GPU/filtros/IA opcional, encoder e envio da composição final. Sem permissão de câmera e sem dependência de root.
- **OBS no PC:** consome a saída processada e é o ponto de validação visual e de latência.
- **Testes:** usar fonte sintética até a S600L chegar. Teste sintético nunca prova compatibilidade física UVC/HID.

## Critérios de aceitação por perfil

- MVP: 1080p30 por 30 min, ≥29,7 FPS, perda ≤1%, latência ponta a ponta p95 ≤250 ms e desvio A/V ≤50 ms.
- Meta: 1080p60 por 60 min, ≥59,4 FPS, perda ≤1%, latência p95 ≤150 ms em LAN cabeada e desvio A/V ≤50 ms.
- Avançado: avaliar 4K30 apenas se a câmera negociar esse modo; reportar 4K nativo separadamente de upscale.
- Proteção facial: nenhum frame cru na saída quando tracking estiver falho ou vencido; usar fallback opaco ou tela neutra.

## Referências

- [Media Foundation: captura UVC e Source Reader](https://learn.microsoft.com/en-us/windows/win32/medfound/audio-video-capture-in-media-foundation)
- [Android MediaCodec](https://developer.android.com/reference/android/media/MediaCodec)
- [Guia SRT do OBS](https://obsproject.com/kb/srt-protocol-streaming-guide)
- [Guia WHIP/WebRTC do OBS](https://obsproject.com/kb/whip-streaming-guide)
- [MediaMTX: publicação e leitura por protocolo](https://github.com/bluenviron/mediamtx/blob/main/docs/2-features/03-publish-and-read.md)
- [Android: permissão de rede local](https://developer.android.com/privacy-and-security/local-network-permission)
- [RootEncoder SrtStream](https://github.com/pedroSG94/RootEncoder/blob/master/library/src/main/java/com/pedro/library/srt/SrtStream.kt)
- [RootEncoder: discussão sobre receiver SRT](https://github.com/pedroSG94/RootEncoder/discussions/1979)
- [srtdroid: API SRT de baixo nível para Android](https://github.com/ThibaultBee/srtdroid)
