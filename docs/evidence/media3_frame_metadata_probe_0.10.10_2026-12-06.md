# Sonda de PTS no ponto de renderização Media3 — Android 0.10.10 — 2026-12-06

## Implementação e build

O APK debug 0.10.10 (`versionCode=38`) foi compilado com `:app:assembleDebug` e instalado por cima da versão anterior, sem apagar dados. No build debug, `VideoFrameMetadataListener` registra uma amostra a cada cinco quadros com `presentationTimeUs`, `releaseTimeNs`, relógios monotônicos Android, velocidade do player e dimensões. A API é chamada no playback thread para quadros prestes a ser renderizados e fornece o PTS e o horário de liberação previsto ([referência oficial Media3](https://developer.android.com/reference/androidx/media3/exoplayer/video/VideoFrameMetadataListener)). Nenhum pixel é lido pelo listener.

O harness sintético também registra o PTS do decodificador FFmpeg no retorno e associa cada PTS à ordem do quadro e ao marcador binário de 16 bits. Exporta as linhas de origem e retorno em CSV e tenta correlacionar PTS do player e do retorno com tolerância de 1 ms. Quando a correlação é validada, `player_frame_stage_latency.csv` separa idade até o callback do player e tempo do callback até o quadro de retorno. `releaseTimeNs` fica registrado como horário previsto, separado do callback observado.

## Validação desta sessão

- `:app:assembleDebug` passou em 47 s. Permaneceram apenas avisos de APIs de cor de barra já existentes.
- O NX809J recebeu a versão 0.10.10 (`versionName=0.10.10`, `versionCode=38`).
- Após a instalação, `dumpsys window` mostrou `NotificationShade` e `mDreamingLockscreen=true`. O ensaio sintético foi interrompido antes de iniciar; não contornei o bloqueio.
- Os scripts PowerShell passaram pelo parser e `git diff --check` passou. Como não houve sessão de vídeo, o callback Media3, o parser de PTS e a atribuição das duas etapas ainda não têm validação dinâmica.
- Nenhuma webcam, áudio, tela ou arquivo de mídia foi usado. Nenhuma tarefa do checklist foi marcada; total **10/87**.

## Próxima verificação

Com o telefone desbloqueado, rodar uma sessão sintética 1080p30/8 Mb/s/30 ms por perna. Exigir pelo menos 100 callbacks de renderização e associação PTS→retorno ≥90%; verificar se `source→player callback + callback→retorno` fecha com a idade ponta a ponta dentro da incerteza de relógio. Se os PTS do player e do retorno não corresponderem, não usar as parcelas para atribuir causa; preservar os CSVs brutos e corrigir o mapeamento primeiro.
