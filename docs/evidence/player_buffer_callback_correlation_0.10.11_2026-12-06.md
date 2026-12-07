# Buffer do player correlacionado aos callbacks — Android 0.10.11 — 2026-12-06

## Implementação

O debug 0.10.11 (`versionCode=39`) registra, a cada cinco quadros, o buffer total mais recente do Media3, o buffer visto pelo `LoadControl` e a idade da amostra. Os valores são copiados em campos `@Volatile` na thread principal; o callback de vídeo só lê os caches e não acessa propriedades do `ExoPlayer` na playback thread. O harness preserva esses campos por quadro no CSV de etapas e só resume snapshots com até 1,5 s.

APK instalado no NX809J, SHA-256 `EED3A489B4E22EF38737A2FF4E553CD06557DC00A9B1ABEB0101BFD76660DA50`. `:app:assembleDebug` passou em 38 s; apenas avisos existentes de `statusBarColor`/`navigationBarColor` depreciados.

## Ensaio sintético

- 30 s a 1920×1080/30 FPS, 8.000 kb/s, SRT solicitado e negociado a 30 ms por perna. Nenhuma webcam, áudio, captura de tela ou gravação de mídia.
- 908 IDs fonte→retorno: idade p50/p95 **340,0/409,0 ms**, mínimo 231,0 ms e máximo 468,7 ms. O harness associou **182/230** callbacks do player a PTS da fonte e IDs de retorno.
- Origem→callback Media3: p50/p95 **201,3/265,2 ms**; callback→retorno ao PC: **136,2/151,5 ms**. A soma por ID bateu com a idade fim a fim correspondente dentro de **0,005 ms**; a incerteza de sincronização PC↔Android foi ≤**9,64 ms**.
- Em 133 callbacks com snapshot de buffer de até 1,5 s de idade, o buffer total reportou p50/p95 **148/253 ms**; o `LoadControl`, **115/118 ms**. A idade dessas amostras foi p50/p95 **731/1.409 ms**. Num recorte mais estrito de até 1 s, houve 89 callbacks e o buffer total p50/p95 foi **148/253 ms**.
- Na janela de 12–16 s, a idade fonte→PC foi **367,1/448,7 ms**; origem→callback **233,3/295,1 ms**; callback→retorno **143,8/172,0 ms**. Os 12 snapshots frescos dessa janela deram buffer total **161/253 ms** e `LoadControl` **117/118 ms** (p50/p95). O buffer total cresceu junto com a etapa anterior ao callback; os snapshots são periódicos e repetidos em vários callbacks, então a associação indica relação temporal, não prova causalidade.
- SRT de entrada: RTT p95 **15,98 ms**, fila p95 **107 ms**, TSBPD 30 ms; saída: RTT p95 **15,14 ms**, fila 1 ms. Zero perdas, retransmissões ou descartes.

## Interpretação e próximo passo

O buffer do Media3 acompanha parte da variação de origem→callback, enquanto a etapa callback→PC permaneceu mais estreita. Isso torna a reprodução/buffering um alvo razoável para um experimento controlado de redução, mas a medição não separa o buffer do tempo de entrada SRT, demux e decodificação. O próximo passo é comparar um limite menor do `LoadControl` em perfil sintético, mantendo 30 ms de SRT, FPS, resolução e bitrate constantes; reverter se houver mais rebuffer, quadros perdidos ou piora do p95. Depois, repetir no caminho físico com a S600L conectada somente ao PC. Meta p95 ≤250 ms aberta; checklist continua **10/87**.

Os CSVs brutos desta rodada permanecem em `%TEMP%\snapdragon-latency-3d7089b34f1d4625985cd95c8ea6803b` nesta estação; o repositório contém os scripts e este resumo agregado.
