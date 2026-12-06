# Baixa latência e orientação — Snapdragon Webcam Lab 0.9.4

Data: 2026-12-06
Dispositivo: REDMAGIC 11 Pro / NX809J, Android 16/API 36
Aplicativo: debug 0.9.4 (`versionCode=22`)
APK SHA-256: `AE060001A6EF6A69432174DE92057206C858F96E42912C9829FD3CB4FCF19736`

## Ajustes aplicados

- SRT usa `latency=60000` (60 ms) nas duas pernas. O parâmetro da URL é especificado em microssegundos; srtdroid 1.10.1 converte para milissegundos antes de configurar a opção nativa.
- O OBS Media Source usa `buffering_mb=0` no ensaio.
- O Media3 padrão força pelo menos 500 ms no caminho de carregamento. Para o fluxo SRT ao vivo, o app agora interrompe o carregamento quando a fila medida pelo LoadControl chega a 250 ms e inicia a reprodução com 50 ms; após rebuffer, espera 100 ms.
- O EGL aplica a matriz atualizada de `SurfaceTexture` às coordenadas convencionais de textura, sem uma segunda inversão vertical manual.
- Diagnósticos privados registram o buffer do player e, separadamente, o buffer observado pelo LoadControl. Nenhum é rotulado como latência ponta a ponta.

## Estimativa de atraso com fonte sintética

Ensaio integrado de 18 s PC → Android → OBS com o padrão `NX809J frame N`, SRT a 60 ms e buffer OBS em 0 MB:

- `open_begin` Android: `2026-12-06T11:11:08.320Z`.
- Amostra do OBS: `2026-12-06T11:11:23.709Z`.
- PTS visível no padrão: `00:00:15.233` (frame 456 a 30 FPS).
- Idade estimada do quadro: `(23.709 − 08.320) − 15.233 = 0.156 s`, aproximadamente **156 ms**.

O contador de teste estava na orientação correta no OBS. O cálculo mede o fluxo sintético desde a abertura da entrada; não mede o instante de exposição do sensor S600L nem o atraso da captura DirectShow antes da criação do quadro sintético. Os relógios PC e Android não foram calibrados por uma fonte comum, então 156 ms é somente uma estimativa nominal, não uma medição precisa. A amostragem OBS introduz incerteza adicional, incluindo ao menos um quadro (~33 ms) e a latência da requisição.

## S600L física

- A câmera ficou conectada somente ao PC. FFmpeg negociou MJPEG 1280×720@30.
- Ensaio de 60 s no perfil SRT 60 ms; o agente registrou 1.774 quadros e cerca de 30 FPS ao longo de 59,16 s de saída. OBS permaneceu a ~30 FPS; 8 de 8 amostras em memória tiveram dimensões 1280×720 e hashes distintos.
- O Android registrou entrada 1280×720, submissões de quadros à prévia e ao encoder, e retorno SRT aberto/em streaming.
- O buffer `player.totalBufferedDuration` em playback ficou entre 466 e 635 ms (p50 557 ms, p95 632 ms). O buffer registrado pelo LoadControl ficou em p50 ~245 ms durante a amostragem estável; amostras de inicialização/outros estados explicam os extremos. São medições de filas internas, não uma medida direta de atraso visual no OBS.
- Nenhum frame físico, áudio ou gravação foi salvo. O conteúdo físico não foi inspecionado visualmente. O teste confirma a continuidade do caminho físico depois do ajuste EGL, mas a orientação do feed da S600L precisa de confirmação visual no OBS.

## Rede e limpeza

- Ping ICMP do PC `192.168.0.237` ao telefone `192.168.0.193`: 5 respostas, mínimo 23 ms, máximo 99 ms, média 72 ms, sem perda ICMP. ICMP não representa o RTT SRT.
- O perfil de 60 ms passou no ensaio de 60 s. A amostra curta de ping é variável; latência SRT menor poderia reduzir margem para retransmissões e requer novo ensaio de estabilidade.
- Sem áudio: os dispositivos globais e fontes WASAPI do OBS foram temporariamente isolados e restaurados pelo harness. Nenhuma regra de Firewall foi alterada. O OBS encerrou, o WebSocket voltou desativado na porta 4455 e a coleção/configuração original foi restaurada.
- O screenshot temporário para orientação continha somente o padrão sintético; ele não foi adicionado ao repositório. Logs do PC e telefone permaneceram em `%TEMP%`.

## Referências técnicas

- [Media3 `DefaultLoadControl`](https://github.com/androidx/media/blob/release/libraries/exoplayer/src/main/java/androidx/media3/exoplayer/DefaultLoadControl.java) — a regra padrão eleva a fila mínima de carregamento para 500 ms.
- [Android `SurfaceTexture.getTransformMatrix`](https://developer.android.com/reference/android/graphics/SurfaceTexture) — coordenadas amostradas devem receber a matriz retornada pela textura.
- [OBS SRT guide](https://obsproject.com/kb/srt-protocol-streaming-guide) — `latency` é configurável e a recomendação depende do RTT da rede.

## Checklist

Nenhuma caixa foi marcada. `SPIKE-04` continua aberto para medição com timestamps correlacionados na câmera física, confirmação visual do feed S600L, validação de áudio e estabilidade prolongada. Total: 10/87; M1: 2/7.
