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
| Captura no Windows | Candidato | Media Foundation/Source Reader oferece enumeração e amostras de dispositivos UVC; validar modos e controles da S600L. |
| Entrada de vídeo no Android | Em avaliação | Comparar WebRTC e MPEG-TS/SRT. O receptor provisório agora compila nos modos SRT caller e listener; nenhum deles foi validado no telefone. |
| Saída Android → OBS | Em avaliação | SRT/MPEG-TS é candidato para o OBS. StreamPack é candidato para codificação/emissão com uma fonte customizada Surface; ainda falta comprovar compatibilidade com o build deste app e testar no NX809J. |
| Áudio | Em avaliação | Preferir áudio UAC capturado pelo PC; provar transporte e sincronismo ou manter áudio no PC com compensação. |
| Interface Windows | Em aberto | Escolher agente local + interface após a prova de transporte. |

## Risco de transporte conhecido

Não assumir que SRT é bidirecional no mesmo aplicativo Android. `srtdroid` expõe socket de baixo nível com `bind/listen/accept`, além de `connect`, `send` e `recv`, então a perna PC → Android pode testar o telefone como listener e o PC como caller. Isso evita abrir um listener SRT no Windows para essa perna, mas ainda não foi testado no aparelho. O código Android e o gerador sintético suportam os dois papéis como candidatos.

A saída Android → OBS permanece aberta. StreamPack documenta streamers SRT e fontes de vídeo customizadas que alimentam o encoder por `Surface`; vídeo customizado por `ByteBuffer` não é suportado no streamer. Isso combina em princípio com a saída EGL/GLES do pipeline, mas a versão atual do SDK ainda precisa compilar no Gradle/SDK deste app e funcionar no NX809J. RootEncoder não oferece recepção SRT/listener segundo seu mantenedor; não usá-lo para a entrada Android. Não fixar protocolo de saída antes do teste M1 e da integração OBS.

Hipótese inicial a medir: entrada PC → Android por WebRTC; saída Android → OBS por SRT/MPEG-TS. Alternativa: entrada SRT com receiver Android validado. A decisão precisa incluir latência ponta a ponta, uso de CPU, cópias, áudio, reconexão, dependências e licenças.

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
- [RootEncoder SrtStream](https://github.com/pedroSG94/RootEncoder/blob/master/library/src/main/java/com/pedro/library/srt/SrtStream.kt)
- [RootEncoder: discussão sobre receiver SRT](https://github.com/pedroSG94/RootEncoder/discussions/1979)
- [srtdroid: API SRT de baixo nível para Android](https://github.com/ThibaultBee/srtdroid)
