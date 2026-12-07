# Sonda de PTS no ponto de renderização Media3 — Android 0.10.10 — 2026-12-06

## Implementação e build

O APK debug 0.10.10 (`versionCode=38`) foi compilado com `:app:assembleDebug` e instalado por cima da versão anterior, sem apagar dados. No build debug, `VideoFrameMetadataListener` registra uma amostra a cada cinco quadros com `presentationTimeUs`, `releaseTimeNs`, relógios monotônicos Android, velocidade do player e dimensões. A API é chamada no playback thread para quadros prestes a ser renderizados e fornece o PTS e o horário de liberação previsto ([referência oficial Media3](https://developer.android.com/reference/androidx/media3/exoplayer/video/VideoFrameMetadataListener)). Nenhum pixel é lido pelo listener.

O harness sintético registra o PTS FFmpeg da fonte e do retorno, o ID visual de 16 bits e o QPC do PC. O encoder de retorno rebaseia o PTS MPEG-TS: numa rodada exploratória, o offset retorno−fonte ficou entre −1,622 e −1,613 s. Por isso, o harness associa `presentationTimeUs` do player ao PTS da fonte (tolerância de 1 ms) e depois associa o mesmo ID visual ao quadro retornado. Não compara os PTS independentes de entrada e saída. `player_frame_stage_latency.csv` separa idade até o callback de metadados do player e callback até o retorno ao PC; `releaseTimeNs` é tratado como horário previsto, separado do callback observado. Os CSVs exportam timestamps com ponto decimal invariável.

## Validação desta sessão

- `:app:assembleDebug` passou em 47 s. Permaneceram apenas avisos de APIs de cor de barra já existentes.
- O NX809J recebeu a versão 0.10.10 (`versionName=0.10.10`, `versionCode=38`).
- O primeiro ensaio revelou acesso a `ExoPlayer` pelo callback de playback thread; o player acusou `ERROR_CODE_FAILED_RUNTIME_CHECK`. A velocidade usada pelo diagnóstico agora é um cache `@Volatile`, atualizado na thread principal. O APK foi recompilado e reinstalado; a nova sessão não teve erro de mídia.
- O parser PowerShell 5.1 rejeitou separadores numéricos `_`; eles foram removidos. A comparação inicial de PTS não encontrava quadros porque comparava a linha temporal de entrada com a de saída. A correlação por PTS de origem + ID visual associou **182/231 callbacks**; os 49 anteriores ao primeiro ID de retorno disponível foram corretamente excluídos.
- Ensaio sintético: **30 s**, 1920×1080/30 FPS, 8.000 kb/s, SRT de 30 ms em cada perna. Foram lidos 1.154 quadros de origem, 910 PTS no retorno e 909 IDs de retorno pareados. Incerteza conservadora do mapeamento Android↔PC ≤**10,40 ms**; desvio estimado −47,7 ppm.
- Idade fonte→PC: **909** amostras, min/p50/p95/máx **264,9/309,4/433,4/507,4 ms**. O recorte associado por quadro teve p50/p95 **308,5/433,7 ms**, sem valores negativos.
- Atribuição para os 182 quadros associados: origem→callback Media3 p50/p95 **169,7/282,5 ms**; callback→retorno ao PC **138,0/156,8 ms**; origem→horário de liberação previsto **215,0/326,6 ms**; liberação→retorno **92,0/110,7 ms**. Os dois estágios observados fecham com a idade ponta a ponta dentro da incerteza de relógio.
- Entre 12–16 s, a idade subiu para p50/p95 **412,3/467,3 ms**. Nesse intervalo, origem→callback teve p50/p95 **272,9/303,9 ms**, enquanto callback→retorno ficou em **143,5/165,0 ms**. Isso localiza a excursão antes do callback do player; essa etapa ainda agrega entrada SRT, demux, buffer e decodificação, portanto não isola sozinha a fila do Media3.
- SRT de entrada: taxa mediana 8,61 Mb/s, RTT p95 9,34 ms, fila p95 77 ms, TSBPD 30 ms, sem perdas/retransmissões/descarte. Saída: RTT p95 9,66 ms, fila p95 1 ms, sem perdas/retransmissões/descarte. O resultado não indica saturação da rede nesta carga; não é uma medição do throughput máximo.
- Parser PowerShell 5.1 e `git diff --check` passaram. Nenhuma webcam, áudio, captura de tela ou mídia gravada foi usada. Nenhuma tarefa do checklist foi marcada; total **10/87**.

## Próxima verificação

Próximo passo: repetir a janela para saber se o pico de 12–16 s é recorrente e correlacionar cada callback com o buffer do player observado no mesmo instante. Se a excursão persistir com SRT estável, investigar demux/buffer/decodificação antes de mudar o transporte ou reduzir o padrão SRT de 30 ms. Depois revalidar o fluxo físico com a S600L conectada somente ao PC; a meta p95 ≤250 ms permanece aberta.
