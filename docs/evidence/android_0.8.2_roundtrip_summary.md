# Evidência — Snapdragon Webcam Lab 0.8.2

Data do ensaio: 2026-12-02 (horário local do aparelho e do PC)
Dispositivo: REDMAGIC 11 Pro / NX809J, Android 16 / API 36
Build: debug, versionCode 10, versionName 0.8.2
APK SHA-256: D60BD93A0FD25594E3825EDBBD32626A662A7BE1B4F853EB310AD98B03D62AA3

## Resultado paisagem

- Fonte sintética do PC: H.264/AAC, 1280×720, 30 FPS, duração 15 s.
- O app registrou: `source_portrait=false`, `device_natural_portrait=true`, `output_target_rotation value=1`.
- Telemetria EGL: quadros submetidos à superfície do encoder em 1280×720.
- Android MediaMetrics: `codec=c2.qti.avc.encoder`, `encoder=1`, `hardware=1`, resolução 1280×720, 384 quadros codificados.
- Receptor FFmpeg do PC, com `-noautorotate`: H.264 High, dimensão bruta 1280×720, 361 quadros decodificados em 12 s. O receptor foi encerrado pelo limite de duração antes da fonte de 15 s.

## Resultado retrato

- Fonte sintética do PC: H.264/AAC, 720×1280, 30 FPS, duração 10 s.
- O app registrou: `source_portrait=true`, `device_natural_portrait=true`, `output_target_rotation value=0`.
- Telemetria EGL: quadros submetidos à superfície do encoder em 720×1280.
- Android MediaMetrics: `codec=c2.qti.avc.encoder`, `encoder=1`, `hardware=1`, resolução 720×1280, 264 quadros codificados.
- Receptor FFmpeg do PC, com `-noautorotate`: H.264 High, dimensão bruta 720×1280, 241 quadros decodificados em 8 s. O receptor foi encerrado pelo limite de duração antes da fonte de 10 s.

## Procedimento e limites

- O PC transmitiu SRT como caller para o listener do telefone. O app enviou o retorno SRT como caller a um listener FFmpeg no PC.
- A correção seleciona a rotação pela proporção do vídeo recebido e pela orientação natural do aparelho.
- Teste sintético de rede local; nenhuma webcam foi usada. Não houve captura de tela, mudança de firewall ou publicação de endereços privados.
- A captura visual no OBS, áudio de retorno, latência ponta a ponta, queda/reconexão e duração prolongada não foram validados.
- O estado temporário de manter a tela acordada foi restaurado após os ensaios (`mStayOn=false`).
