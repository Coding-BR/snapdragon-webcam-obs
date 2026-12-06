# Round-trip físico S600L → NX809J → OBS

Data: 2026-12-06  
Projeto: Snapdragon Webcam Lab  
Telefone: REDMAGIC 11 Pro / NX809J, Android 16 (API 36)  
App: debug 0.9.3 (`versionCode=21`), SHA-256 `3A78E7A61E8B4FF6AFBA416CF257778BF0A206C35D8F29C475990F286643E321`  
Webcam: EMEET SmartCam S600L ligada por USB somente ao PC; ID local hasheado `cam-51918c6ee6c5`  
PC: agente PowerShell + FFmpeg 9.1 Full (Gyan), DirectShow; OBS Studio 33.0.3, obs-websocket 5.7.6

## Ensaio contínuo de 18 s

- A câmera negociou MJPEG 1280×720 a 30 FPS. O agente converteu o vídeo para H.264 1280×720 a 30 FPS (~1,8 Mb/s no log do FFmpeg) e enviou por SRT ao telefone.
- O diagnóstico Android registrou entrada 1280×720, quadros submetidos à prévia e ao encoder até a contagem 540, e `output_open=true`/`output_streaming=true`.
- A fonte Media Source no OBS chegou a `OBS_MEDIA_STATE_PLAYING`, reportou aproximadamente 30 FPS e produziu seis amostras em memória, todas 1280×720 e com hashes distintos.
- O harness terminou com sucesso e verificou que o processo OBS foi encerrado e que os arquivos de configuração WebSocket e coleção de cenas foram restaurados byte a byte.

## Interrupção e recuperação — ensaio de 36 s

- O listener da fonte física foi interrompido após 12,9 s e reiniciado em 20,3 s; a câmera permaneceu conectada ao PC.
- O Android registrou `player_is_playing=false`, erro de transporte (`read_failed`, `SocketException`) e depois `player_is_playing=true`.
- O OBS recebeu oito amostras distintas no total. Cinco amostras posteriores à reinicialização também eram distintas, todas 1280×720. A contagem do encoder Android avançou de 360 até mais de 1.000 quadros durante a sessão.
- O primeiro ensaio de recuperação foi rejeitado pelo harness porque exigia o evento interno `input_reconnect_scheduled`, que não apareceu nessa rota. A observação dinâmica mostrou a falha de socket, a retomada do player e novos quadros no OBS. O critério do harness foi corrigido para exigir esses sinais observáveis e a repetição passou.

## Isolamento de áudio e limpeza

- A entrada DirectShow foi aberta explicitamente como vídeo (`video=...`); nenhum stream de áudio foi solicitado.
- Antes de iniciar o OBS, o harness desativou temporariamente as fontes globais e fontes WASAPI da coleção ativa, usando `device_id=disabled`. O log da execução concluída não tem inicialização de dispositivo WASAPI nem referência ao microfone da S600L.
- Nenhum vídeo, áudio ou imagem foi gravado. As amostras PNG foram consultadas pela API do OBS em memória e reduzidas a dimensões e hashes.
- Após a execução: processo OBS encerrado, WebSocket desativado na porta original 4455 e coleção/configuração restauradas byte a byte. Nenhuma regra de Firewall foi alterada.

## Limites

- Este ensaio comprova o caminho físico de vídeo e uma recuperação após interrupção da fonte em 720p30 por cerca de 36 s. Não mede latência ponta a ponta, percentis entre relógios PC/Android, perdas correlacionadas, estabilidade de 30/60 minutos, áudio sincronizado, prévia visual do telefone ou qualidade subjetiva.
- Por isso, `SPIKE-04`, `WIN-04`, `OBS-03/04` e `HW-01/03/04` continuam abertos; nenhuma caixa do plano foi marcada por este ensaio isolado.
- Os logs brutos e amostras temporárias permaneceram fora do repositório, em `%TEMP%` e no log local do OBS.
