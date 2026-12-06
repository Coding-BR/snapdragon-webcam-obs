# Round-trip físico da EMEET no Android 0.9.7 e OBS — 2026-12-06

## Configuração

- EMEET SmartCam S600L conectada por USB somente ao PC e selecionada pelo ID local `cam-51918c6ee6c5`.
- Captura DirectShow/MJPEG solicitada e negociada a 1280×720/30 FPS; rotação de 0° no PC.
- NX809J/API 36 com Snapdragon Webcam Lab 0.9.7 (`versionCode=25`, APK SHA-256 `AB781980B80C385A7D0FF72467633A51333C4CF0499563907AE9D6C925EF759E`).
- SRT a 30 ms por perna; portas de ensaio UDP 39712 (entrada) e 39713 (retorno).
- OBS Studio 33.0.3 e obs-websocket 5.7.6; ensaio de 18 s com uma Media Source temporária em listener.

## Resultado

- OBS reportou a fonte em `OBS_MEDIA_STATE_PLAYING`, 1280×720 e aproximadamente 30 FPS.
- Seis amostras da fonte foram consultadas em memória: dimensões 1280×720 e seis hashes distintos.
- O Android registrou entrada 1280×720, submissões à prévia e ao encoder e saída SRT aberta/em streaming.
- A captura física e o retorno ao OBS passaram no build 0.9.7. A ferramenta de OBS agora lê a versão esperada do `app/build.gradle.kts`; antes, recusava qualquer versão diferente de 0.9.6.

## Limites e limpeza

- Neste ensaio original, a orientação não foi inspecionada. Um reteste físico posterior no mesmo build 0.9.7, com rotação 0°, inspecionou uma amostra de retorno no OBS e a imagem estava em pé; a inversão relatada pelo usuário não foi reproduzida. A evidência anterior do build 0.9.6 está em [orientação física](s600l_android_0.9.6_orientation_fix_2026-12-06.md).
- O ensaio não mediu latência física nem áudio sincronizado. A webcam nunca foi conectada ao telefone.
- O reteste de orientação consultou uma amostra visual local do retorno apenas para inspeção; nenhum vídeo ou áudio foi gravado e a amostra não foi adicionada ao Git. O OBS encerrou, cena/configuração temporárias foram restauradas e nenhuma regra de Firewall foi alterada.
- Logs sanitizados ficaram em `%TEMP%\snapdragon-obs-roundtrip-40574e5f7f2d4247ae1efd9fb5e1a651`; nenhum log bruto foi adicionado ao Git.

Nenhuma tarefa do plano foi marcada; o total permanece 10/87.
