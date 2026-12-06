# EMEET S600L: captura física inicial no PC

Data: 2026-12-06
Projeto: Snapdragon Webcam Lab
Hardware: EMEET SmartCam S600L conectada por USB ao PC
Aplicativo: Snapdragon Webcam Lab Android 0.9.3 instalado no NX809J, mas não iniciado neste ensaio
Captura: FFmpeg 9.1 Full (Gyan), DirectShow, saída `null`

## Identificação e privacidade

O Windows enumerou a câmera como `EMEET SmartCam S600L`, VID `328F`, PID `00EF`. O CLI criou o ID local hasheado `cam-51918c6ee6c5`; duas enumerações consecutivas produziram o mesmo ID. A seleção por ID foi usada para consultar as opções DirectShow. O moniker/serial bruto não foi registrado.

## Modos anunciados

| Formato | Resolução | FPS anunciado |
| --- | --- | ---: |
| MJPEG | 3840×2160 | 30 |
| MJPEG | 2560×1440 | 30 |
| MJPEG | 1920×1080 | 30–60 |
| MJPEG | 1280×960 | 30 |
| MJPEG | 1280×720 | 30–60 |
| MJPEG | 1024×576 | 30–60 |
| MJPEG | 960×720 | 30 |
| MJPEG | 800×600 | 30 |
| MJPEG | 640×480 | 30 |
| MJPEG | 640×360 | 30–60 |
| YUY2 | 640×480 | 30 |
| YUY2 | 640×360 | 30 |

## Capturas curtas descartadas

| Pedido | Modo negociado | Quadros / janela | Resultado |
| --- | --- | ---: | --- |
| 1280×720@30 | MJPEG 1280×720, 30 FPS | 240 / 7,99 s | ~30 FPS, sem erro |
| 1920×1080@30 | MJPEG 1920×1080, 30 FPS | 240 / 7,99 s | ~30 FPS, sem erro |
| 1920×1080@60 | MJPEG 1920×1080, 60 FPS | 481 / 8,01 s | ~60 FPS, sem erro |
| 3840×2160@30 | MJPEG 3840×2160 pedido; opção anunciada a 30 FPS | 135 / 7,96 s | ~16 FPS; buffer DirectShow cheio e quadros descartados |

Os três primeiros modos completaram as capturas selecionadas sem erro. Para 4K30, o FFmpeg reportou velocidade inferior a tempo real e avisos de buffer cheio; esta configuração não sustentou o modo em tempo real. Não foi isolado se o limite vem de decodificação MJPEG, CPU, USB ou outra parte do PC.

## Limites

Os quadros foram descartados pelo muxer `null`; nenhuma imagem, áudio ou gravação foi salva. Não houve tráfego para o telefone ou OBS, ensaio contínuo, medição de latência, análise de HID/UAC, controle UVC ou leitura de velocidade USB. A prévia visual da câmera não foi inspecionada. A integração S600L → NX809J → OBS permanece pendente.
