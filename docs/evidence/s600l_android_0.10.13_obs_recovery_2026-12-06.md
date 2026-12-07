# Recuperação física da S600L após reinício da captura — Android 0.10.13 — 2026-12-06

## Configuração e interrupção

- EMEET SmartCam S600L conectada por USB somente ao PC; ID DirectShow `cam-51918c6ee6c5`.
- REDMAGIC 11 Pro / NX809J, Android 16/API 36, app debug 0.10.13 (`versionCode=41`), desbloqueado.
- OBS Studio 33.0.3, obs-websocket 5.7.6.
- 1280×720 a 30 FPS, rotação 0°, SRT configurado em 30 ms por perna.
- O ensaio durou 48 s. O harness encerrou a captura do PC por 5 s e iniciou um novo processo; não alterou Wi‑Fi nem desativou a interface de rede.

## Resultado

- A parada começou no segundo 19,1 da sessão; a nova captura iniciou no segundo 26,7.
- O Android registrou falha do transporte depois que a reprodução parou e, em seguida, retomada do player.
- OBS permaneceu em `OBS_MEDIA_STATE_PLAYING`, com FPS ativo ~30.
- O OBS teve 8/8 amostras 1280×720 distintas no total; as cinco amostras após o reinício eram todas distintas.
- O harness confirmou entrada Android em 1280×720, submissões ao encoder e prévia, saída aberta/em streaming e negociação da câmera a 1280×720/30.
- A execução removeu a cena/entrada temporárias, restaurou a coleção do OBS e encerrou o OBS e os agentes auxiliares.

## Limites e privacidade

O ensaio valida parada/reinício do processo de captura no PC e recuperação do player/OBS. Não valida perda de Wi‑Fi, troca de rede, perda/atraso de pacotes, retomada após suspensão do telefone, latência ponta a ponta, sincronismo A/V ou estabilidade prolongada. Não houve gravação de vídeo/áudio; screenshots foram convertidos em hashes e dimensões em memória, sem salvar imagens. A telemetria detalhada permaneceu em `%TEMP%\snapdragon-obs-roundtrip-6c173595e0c34ad88dc827fdf6ccca7f` e não foi publicada.
