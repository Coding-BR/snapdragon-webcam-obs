# S600L com orientação corrigida — Android 0.9.6 — 2026-12-06

## Correção observada

A prévia do OBS durante um ensaio PC → NX809J → OBS mostrou que a rotação PC de 180° (`hflip,vflip`) deixava a pessoa e o ambiente de cabeça para baixo. O agente da webcam agora usa 0° por padrão; `-CameraRotationDegrees 180` continua disponível para outro posicionamento físico.

## Ensaio integrado

- Webcam EMEET SmartCam S600L conectada por USB somente ao PC.
- DirectShow/FFmpeg 9.1: MJPEG 1280×720 a 30 FPS; rotação 0° no PC.
- NX809J/API 36 com Snapdragon Webcam Lab 0.9.6 (`versionCode=24`, SHA-256 `8AFFA39BCB803193B68CF948E1FBF8328C5483165D54EA17CF5F99BDA3A15B0D`).
- SRT configurado a 30 ms em cada perna.
- Duração configurada: 36 s. OBS Studio 33.0.3/obs-websocket 5.7.6 recebeu a fonte em estado `PLAYING`; 8/8 amostras de 1280×720 tinham hashes distintos e o OBS reportou ~30 FPS.
- Telemetria Android confirmou entrada, submissões à prévia e ao encoder e saída SRT aberta/em streaming.
- Inspeção visual da prévia durante o fluxo confirmou a orientação correta.

## Limites e privacidade

As imagens retornadas pelo OBS ficaram apenas em memória para conferir dimensão e hashes; a inspeção visual não foi salva. Nenhum arquivo de imagem, vídeo ou áudio foi criado. Entradas globais de áudio e cena temporária do OBS foram restauradas. A latência física ponta a ponta, o áudio e a estabilidade prolongada permanecem sem validação. O plano continua em 10/87; nenhuma caixa foi marcada.
