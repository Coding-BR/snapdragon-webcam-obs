# Correção de orientação da S600L no PC

Data: 2026-12-06
Hardware: EMEET SmartCam S600L, USB conectado somente ao PC
Captura/encode: FFmpeg 9.1, DirectShow MJPEG, 1280×720 a 30 FPS

## Alteração

O agente do PC aplica `hflip,vflip` ao modo `camera` antes de codificar. Isso gira a imagem em 180° sem alterar suas dimensões. O padrão é `-CameraRotationDegrees 180`; use `-CameraRotationDegrees 0` para desativar. A webcam continua ligada somente ao PC; o caminho Android não mudou.

## Verificação local

- O filtro FFmpeg `hflip,vflip` passou por uma sonda sintética de um quadro.
- A S600L abriu por DirectShow em MJPEG 1280×720@30.
- O agente enviou 300 quadros H.264 em 10,03 s por SRT loopback, mantendo 1280×720 e aproximadamente 30 FPS.
- O receptor local decodificou 299 quadros e descartou a saída no muxer `null`.
- Nenhuma imagem, áudio ou gravação foi salva.

## Tentativa pelo OBS e limite

O teste integrado iniciado em seguida parou antes de abrir a webcam: o OBS iniciou e aceitou a conexão WebSocket, mas não respondeu ao pedido `CreateScene` em 30 s. O harness encerrou a instância e confirmou a restauração byte a byte da configuração WebSocket e da coleção de cenas. Nenhum quadro físico foi capturado nessa tentativa.

A imagem física continua sem inspeção visual. A rotação configurada segue o relato do usuário; confirmar no feed da aplicação/OBS continua pendente. Nenhuma caixa do plano foi marcada.
