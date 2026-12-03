# Snapdragon Webcam Lab 0.9.3 — integração sintética com OBS

Data: 2026-12-02

## Configuração

- Aparelho: NX809J, Android 16 / API 36, Snapdragon Webcam Lab debug 0.9.3 (`versionCode=21`).
- PC: Windows, OBS Studio 33.0.3, obs-websocket 5.7.6.
- Origem: vídeo sintético MPEG-TS/H.264 gerado pelo agente do PC; webcam física e áudio não foram usados.
- Caminho: agente PC em modo listener → SRT caller no telefone → Media Source sintética temporária do OBS em modo listener.
- Comando: `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\obs_synthetic_roundtrip.ps1 -PcAddress 'PC_PRIVATE_IPV4' -DurationSeconds 18`.
- Duração configurada: 18 s. Portas padrão do ensaio: entrada PC `39712`, retorno/OBS `39713`.

## Resultado observado

- O OBS reportou a fonte em `OBS_MEDIA_STATE_PLAYING` e aproximadamente `30.00 FPS` ativos.
- Seis amostras PNG da fonte sintética foram lidas em memória pela API do OBS; as seis tinham `1280×720` e hashes SHA-256 distintos.
- O diagnóstico local do Android registrou entrada `1280×720`, submissões de quadros à superfície de prévia e ao encoder até pelo menos 540 quadros, e retorno SRT com `output_open=true` e `output_streaming=true`.
- O ensaio encerrou com sucesso. A saída não foi gravada em arquivo; não houve captura da tela do telefone nem da área de trabalho.

## Limites

O teste confirma o caminho de vídeo sintético PC → NX809J → fonte OBS com a versão 0.9.3. As amostras de imagem foram apenas comparadas por dimensão e hash, sem inspeção visual. Não foram medidos PTS correlacionados ou latência ponta a ponta, não foi provocada uma interrupção independente, não foi testado áudio e não foi usada a EMEET S600L. Portanto, `SPIKE-04` permanece aberto; M1 continua em **2/7** e o total em **8/87**.

O harness iniciou o OBS com um WebSocket temporário autenticado, uma senha aleatória e uma porta efêmera. Ao terminar, fechou a instância, removeu a cena e a fonte temporárias e restaurou os bytes originais da coleção de cenas e da configuração WebSocket. Verificação final: OBS encerrado; `server_enabled=false`, autenticação preservada e porta original `4455`.

O diagnóstico bruto do telefone permaneceu em `%TEMP%\snapdragon-obs-roundtrip-*` e não foi adicionado ao repositório.
