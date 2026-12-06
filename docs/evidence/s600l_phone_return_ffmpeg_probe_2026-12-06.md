# S600L com rotação: PC → NX809J → FFmpeg no PC

Data: 2026-12-06
Webcam: EMEET SmartCam S600L, conectada por USB somente ao PC
App: Snapdragon Webcam Lab debug 0.9.4 (`versionCode=22`), NX809J/API 36
Transporte: SRT, 60 ms por perna

## Resultado

- `pc_agent.ps1 -Mode camera` aplicou `hflip,vflip` (180°) antes da codificação H.264.
- DirectShow capturou MJPEG 1280×720 a 30 FPS. O telefone registrou a entrada 1280×720, submissões de quadros à prévia e ao encoder, `output_open=true` e `output_streaming=true`.
- O receptor SRT FFmpeg no PC decodificou 450 quadros H.264 1280×720 em 15 s e os descartou no muxer `null`.
- Não houve `player_error` durante o período de retorno. Um `read_failed`/`SocketException` foi registrado após o limite configurado encerrar o agente de origem.

## Escopo e limites

Não foram usados OBS, áudio ou gravação. Nenhum quadro ou imagem foi salvo; somente contagens e estados de diagnóstico foram lidos. Isso confirma o caminho de vídeo físico com a rotação aplicada até um receptor local no PC. A orientação visual da S600L ainda precisa de confirmação no preview/OBS.

O ensaio integrado pelo OBS não chegou à captura: a inicialização parou em um diálogo de recuperação após o fechamento forçado de uma instância anterior. Nenhuma caixa do plano foi marcada. Logs brutos ficaram em `%TEMP%` e não foram adicionados ao repositório.
