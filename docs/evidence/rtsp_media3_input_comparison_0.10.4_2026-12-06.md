# Entrada RTSP no Media3: comparação experimental com SRT

Data: 2026-12-06
Aplicativo: Android 0.10.4 (`versionCode=32`)
Dispositivo receptor/processador: NX809J / Android 36
Escopo: vídeo sintético, sem webcam física

## Pergunta

Verificar se a entrada RTSP/H.264 sobre RTP/TCP oferece menor latência e buffer que a entrada SRT no app. A arquitetura do produto permanece: webcam EMEET conectada por USB ao PC; PC envia vídeo ao telefone; telefone processa e retorna ao PC/OBS. Esta comparação não conectou a webcam ao telefone e não validou a câmera física.

## Método

- O PC e o NX809J permaneceram na mesma LAN. O aplicativo 0.10.4 recebeu um emissor sintético 1280×720 a 30 FPS e retornou vídeo H.264/SRT ao receptor Windows.
- Foram executadas três janelas SRT diretas e duas janelas RTSP/RTP-TCP de 30 segundos. A janela de idade começou no primeiro quadro retornado; o retorno SRT pediu 30 ms de latência.
- Para RTSP, o FFmpeg sintético publicou SRT em loopback para MediaMTX 1.22.1; o telefone leu o endpoint RTSP do MediaMTX pela LAN. Entrada e retorno SRT mantiveram a mesma saída Android/PC.
- A idade foi calculada por IDs embutidos no padrão sintético, pareando o contador do quadro no PC de origem com sua chegada ao receptor PC. Isso mede o pipeline completo de teste e não uma latência unidirecional de rádio.
- O app expôs estatísticas de saída SRT. O Media3 RTSP não expõe contadores RTP de perda/retransmissão no painel usado.
- O teste não gravou mídia, áudio ou tela. Os logs e CSVs ficaram em `%TEMP%` e foram usados para registrar as estatísticas abaixo.

## Interoperabilidade RTSP

O RTSP do MediaMTX anunciava uma linha de nome de sessão SDP `s=` cujo valor era um espaço. O parser do Media3 1.11.1 retornou `Malformed SDP line`. O FFmpeg conseguiu abrir o endpoint original e recebeu 117 quadros em 4 segundos, então a falha foi localizada no parser do Media3, antes de uma comparação de vídeo bem-sucedida.

Para testar o restante do caminho sem alterar o conteúdo de mídia, o harness iniciou um proxy TCP local entre o telefone e o MediaMTX. Na resposta SDP, o proxy troca somente a linha de sessão em branco por `s=SnapdragonWebcamLab` e recalcula `Content-Length`; os pedidos RTSP e os pacotes RTP intercalados são encaminhados sem alteração. O teste Android passou com essa normalização. Portanto, o resultado comprova o caminho app→decodificador→EGL→retorno com o SDP normalizado; não comprova conexão direta do Media3 ao SDP original do MediaMTX.

## Resultados

Idade fonte→retorno e percentis do buffer reportado pelo player Android:

| Entrada | Amostras pareadas | Idade p50 | Idade p95 | RTT de saída SRT p95 | Fila de saída p95 | Perdas de saída | Buffer do player p95 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| SRT, rodada 1 | 907 | 298,4 ms | 324,5 ms | 7,53 ms | — | 0 | 440 ms |
| SRT, rodada 2 | 943 | 415,4 ms | 447,8 ms | 26,55 ms | 67 ms | 0 na saída; 5 incrementos no contador de perda da entrada | 355 ms |
| SRT, rodada 3 | 907 | 312,2 ms | 330,9 ms | 6,74 ms | 1 ms | 0 | 342 ms |
| RTSP/RTP-TCP, rodada 1 | 909 | 296,9 ms | 368,9 ms | 10,80 ms | 7 ms | 0 | 630 ms |
| RTSP/RTP-TCP, rodada 2 | 914 | 295,2 ms | 371,3 ms | 5,61 ms | 1 ms | 0 | 643 ms |

RTT SRT de entrada p95 foi 7,88 ms, 25,79 ms e 5,93 ms nas três rodadas SRT. Na rodada variável (SRT 2), RTT p95 da entrada/saída foi 25,79/26,55 ms e fila p95 de entrada/saída 16/67 ms. Na SRT 3, fila p95 de entrada/saída foi 14/1 ms. As execuções SRT estáveis usadas para comparação de cauda são as rodadas 1 e 3; a rodada 2 está preservada para representar a variação observada, não incorporada como se fosse estável.

Uma execução exploratória RTSP de 12 s deu p50/p95 327,5/567,9 ms. Ela não integra a comparação principal porque foi curta e incluía a cauda de inicialização. As duas execuções RTSP de 30 s foram mantidas acima.

## Interpretação e decisão

- As medianas RTSP ficaram próximas das medianas SRT estáveis. O p95 RTSP foi 38,0–46,8 ms maior que os p95 SRT estáveis de 324,5 e 330,9 ms.
- O buffer p95 do player Android nas rodadas RTSP foi 630/643 ms, contra 440/342 ms nas rodadas SRT estáveis. A implementação RTSP não melhorou a cauda nem reduziu o buffer acumulado.
- A rodada SRT 2 atingiu p95 447,8 ms e teve picos de RTT/filas e incrementos de perda de entrada. Ela impede afirmar que SRT seja invariavelmente melhor; demonstra que o comportamento de rede/player varia e exige mais investigação.
- O RTSP de entrada do Media3 também não forneceu uma janela dinâmica de live edge que resolvesse a acumulação observada. A implementação fica experimental e opcional. SRT continua como transporte de mídia padrão até outra rota passar em comparação lado a lado e no critério p95 ≤250 ms.
- O LocalSend continua útil como referência de descoberta automática. Descoberta UDP multicast é uma etapa de controle; a API REST HTTP(S) de transferência de arquivos não substitui o transporte contínuo de quadros. O beacon multicast já implementado no projeto permanece separado do fluxo de vídeo SRT.

## Artefatos e validação

- Build debug 0.10.4: SHA-256 `1DCFA2A997756737C41ED70759A7ACC32CD6DCC0D1E54CA35ABD7419557920E7`.
- Implementação de entrada RTSP e diagnóstico da cadeia de causas do player no app Android.
- `tools/measure_synthetic_roundtrip_latency.ps1 -InputTransport srt|rtsp` prepara a comparação; no modo RTSP, inicia MediaMTX e o proxy SDP restrito ao endereço privado informado. O modo SRT permanece padrão.
- `assembleDebug` passou antes das medições. O resultado desta evidência é sintético; a webcam EMEET não foi aberta por esse ensaio.
- Nenhum critério do plano foi marcado como concluído. O projeto permanece em 10/87; a meta de p95 ≤250 ms, o teste físico com 0.10.4 e a comparação de WebRTC no NX809J continuam abertos.

## Referências técnicas

- [Media3: RTSP](https://developer.android.com/media/media3/exoplayer/rtsp)
- [Media3 1.11.1: implementação de RtspMediaSource](https://github.com/androidx/media/blob/1.11.1/libraries/exoplayer_rtsp/src/main/java/androidx/media3/exoplayer/rtsp/RtspMediaSource.java)
- [Protocolo LocalSend](https://github.com/localsend/protocol/blob/main/README.md)
