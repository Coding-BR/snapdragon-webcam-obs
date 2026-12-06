# S600L física com Android 0.9.6 — 2026-12-06

## Rota PC → NX809J → PC

- Primeiro ensaio físico desta série: a EMEET SmartCam S600L permaneceu conectada por USB somente ao PC. DirectShow negociou MJPEG 1280×720 a 30 FPS. O agente Windows aplicou `hflip,vflip` (180°) antes da codificação H.264; o Android não abriu a câmera USB.
- NX809J/API 36 executou Snapdragon Webcam Lab 0.9.6 (`versionCode=24`, APK SHA-256 `8AFFA39BCB803193B68CF948E1FBF8328C5483165D54EA17CF5F99BDA3A15B0D`). SRT usou 30 ms em cada perna.
- Em 30 s de teste, o Android registrou vídeo de entrada 1280×720, prévia e encoder, com saída SRT aberta/em streaming. O retorno FFmpeg recebeu H.264 1280×720: 891 quadros em 29,20 s de PTS, aproximadamente 30,48 FPS. Não houve erro fatal do player/saída, erro fatal do FFmpeg nem nova tentativa de conexão ao listener.
- Os quadros foram decodificados e descartados no muxer `null`; nenhum arquivo de imagem, vídeo ou áudio foi criado.

## Integração OBS

- Um ensaio físico separado de 18 s usou a mesma webcam, a mesma rotação de 180° no PC, o mesmo APK 0.9.6 e SRT a 30 ms por perna.
- OBS Studio 33.0.3/obs-websocket 5.7.6 recebeu a fonte em estado `PLAYING`. As seis amostras de fonte em memória tinham 1280×720 e hashes distintos; OBS reportou aproximadamente 30 FPS. O Android registrou entrada, submissões à prévia e encoder e saída SRT aberta/em streaming.
- O harness criou e removeu uma cena temporária, desativou temporariamente entradas globais de áudio e restaurou a configuração. Nenhum áudio foi aberto ou salvo. Nenhuma imagem ou gravação foi persistida; as amostras serviram somente para medir dimensões e mudança de quadros.

## Limites e progresso

Este primeiro ensaio confirmou transporte e quadros ativos, mas não validou a orientação. Uma inspeção visual posterior constatou que os 180° deixavam a cena invertida; o padrão foi alterado para 0° e validado em um novo ensaio OBS. Consulte [orientação corrigida e confirmada](s600l_android_0.9.6_orientation_fix_2026-12-06.md). A latência física ponta a ponta ainda não foi medida: o ensaio com marcadores usa uma fonte sintética e não mede a exposição da webcam. Áudio, perda real de Wi-Fi e estabilidade longa permanecem pendentes.

Nenhuma tarefa foi marcada: o plano segue em **10/87**. Logs de diagnóstico permaneceram em `%TEMP%`; nenhum arquivo de mídia foi adicionado ao Git.
