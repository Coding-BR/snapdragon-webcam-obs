# S600L: comparação local de encoder 1080p60 — 2026-12-06

## Método

- Câmera: EMEET SmartCam S600L por DirectShow, MJPEG 1920×1080 a 60 FPS, ligada somente ao PC.
- Máquina: AMD Ryzen 7 5800H com Radeon Graphics, 8 núcleos/16 threads; Windows; FFmpeg 9.1 full build (gyan.dev).
- Cada variante capturou por aproximadamente 8 s, codificou H.264 a 1.800 kbit/s (`maxrate=1.800k`, `bufsize=3.600k`), GOP 60, sem B-frames, yuv420p, e descartou a saída no muxer `null`. Nenhum arquivo de imagem/vídeo/áudio foi escrito; não houve tráfego de rede nem conexão com o telefone/OBS.

## Resultados

| Encoder/configuração | Quadros | Taxa/tempo de mídia | CPU do processo (user+kernel) | RSS máximo | Resultado |
| --- | ---: | ---: | ---: | ---: | --- |
| `libx264`, `ultrafast`, `zerolatency` | 481 | 8,01 s; ~60,1 FPS; speed 1,01× | 13,359 s | 242.988 KiB | Tempo real, sem erro ou alerta de buffer cheio |
| `h264_amf`, `ultralowlatency`, `speed`, `vbr_latency`, `latency=1`, `async_depth=1` | 481 | 7,99 s; ~60,2 FPS; speed 1,00× | 7,485 s | 125.500 KiB | Tempo real, sem erro ou alerta de buffer cheio |
| `h264_mf`, `live_streaming`, `ld_vbr`, sem perfil forçado | 481 | 8,01 s; ~60,1 FPS; speed 1,00× | 18,906 s | 746.612 KiB | Tempo real; maior custo de CPU e memória neste host |

Uma tentativa adicional com `h264_mf -hw_encoding 1` não abriu o encoder neste host/configuração e não codificou quadros. A forma usada pelo agente não força essa opção; o ensaio `h264_mf` da tabela é o modo sem forçar hardware. Também foi constatado que `h264_mf` rejeita `-profile:v main`; o agente agora omite esse parâmetro para esse encoder.

AMF reduziu o tempo de CPU do processo em aproximadamente 44% e o RSS máximo em aproximadamente 48% frente a x264 nesta única execução local. Os três resultados são amostras curtas e não caracterizam estabilidade térmica prolongada.

## Decisão

`tools/pc_agent.ps1`, `tools/obs_synthetic_roundtrip.ps1` e `tools/measure_physical_camera_roundtrip.ps1` agora aceitam `-VideoEncoder auto|libx264|h264_amf|h264_mf`. `auto` conserva a seleção anterior (libx264 primeiro, Media Foundation como fallback). AMF é opt-in porque este ensaio não avaliou qualidade/cor percebida nem o fluxo pela LAN/SRT/Android/OBS. Uma comparação ponta a ponta deve confirmar compatibilidade, p95, perdas, FPS e qualidade antes de mudar o padrão.

**Estado do plano:** nenhuma caixa foi marcada. O ensaio não valida `WIN-04`, `HW-04/05`, `SPIKE-04` nem o transporte PC→Android.

## Validação SRT local do AMD AMF

Depois do benchmark de câmera para `null`, `pc_agent.ps1` transmitiu uma fonte sintética 1280×720@30 por 10 s com `h264_amf` a um listener SRT em loopback. O agente enviou 299 quadros; o FFmpeg receptor decodificou 298 quadros H.264 e terminou com exit code 0. A saída foi descartada em `null`. O receptor usou demuxer padrão: uma tentativa anterior com `-fflags +nobuffer` não preservou o início do fluxo e não foi usada como validação.

Isso confirma compatibilidade do bitstream AMF com MPEG-TS/SRT em loopback PC→PC. Não valida Wi‑Fi, telefone, Android, OBS, latência ponta a ponta nem qualidade visual. AMF permanece opcional até o ensaio real pelo NX809J.
