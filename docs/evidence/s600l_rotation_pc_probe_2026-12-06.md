# Sonda inicial de rotação da S600L no PC

Data: 2026-12-06
Hardware: EMEET SmartCam S600L, USB conectado somente ao PC
Captura/encode: FFmpeg 9.1, DirectShow MJPEG, 1280×720 a 30 FPS

## Alteração

Esta sonda inicial usou `hflip,vflip` no modo `camera`, girando a imagem em 180° sem alterar dimensões. Ela verificou codificação e transporte, não a orientação visual. Uma inspeção posterior da prévia física do OBS mostrou que 180° deixava a cena invertida. O padrão atual é `-CameraRotationDegrees 0`; `180` permanece como opção. A webcam continua ligada somente ao PC; o caminho Android não mudou.

## Verificação local

- O filtro FFmpeg `hflip,vflip` passou por uma sonda sintética de um quadro.
- A S600L abriu por DirectShow em MJPEG 1280×720@30.
- O agente enviou 300 quadros H.264 em 10,03 s por SRT loopback, mantendo 1280×720 e aproximadamente 30 FPS.
- O receptor local decodificou 299 quadros e descartou a saída no muxer `null`.
- Nenhuma imagem, áudio ou gravação foi salva.

## Tentativa pelo OBS e limite

O teste integrado iniciado em seguida parou antes de abrir a webcam: o OBS iniciou e aceitou a conexão WebSocket, mas não respondeu ao pedido `CreateScene` em 30 s. O harness encerrou a instância e confirmou a restauração byte a byte da configuração WebSocket e da coleção de cenas. Nenhum quadro físico foi capturado nessa tentativa.

O ensaio integrado posterior validou a orientação sem rotação no PC e confirmou a cena em pé na prévia do OBS; veja [a evidência física atualizada](s600l_android_0.9.6_orientation_fix_2026-12-06.md). Nenhuma caixa do plano foi marcada.
