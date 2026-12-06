# Auditoria do live edge no Media3 ProgressiveMediaSource — 2026-12-06

## Resultado da inspeção upstream

O app fixa Media3 `1.11.1` e entrega a entrada SRT por `ProgressiveMediaSource.Factory` com `SrtDataSource`. A [documentação oficial de live streaming do Android](https://developer.android.com/media/media3/exoplayer/live-streaming) distingue streams adaptativos de progressivos: o stream adaptativo publica uma janela que avança com o relógio; o progressivo não tem essa janela e pode ser reproduzido somente em uma posição. A configuração de live offset descrita nessa página se aplica ao caso adaptativo.

No [código upstream de `ProgressiveMediaSource` da tag 1.11.1](https://github.com/androidx/media/blob/1.11.1/libraries/exoplayer/src/main/java/androidx/media3/exoplayer/source/ProgressiveMediaSource.java#L2137-L2156), `notifySourceInfoRefreshed()` cria `SinglePeriodTimeline` com `isDynamic=false`, enquanto repassa `timelineIsLive` como `useLiveConfiguration`. Isso corresponde à telemetria já observada: `live=true`, `dynamic=false` e live offset indisponível. Não é um erro de URL SRT nem uma configuração de `LiveConfiguration` que falte ao app.

## Consequência para o projeto

- `LoadControl` ainda controla quando o player solicita mais dados e quanto mantém em buffer; ele não transforma uma timeline progressiva em janela live móvel nem descarta automaticamente conteúdo velho até o live edge.
- Reduzir novamente os limites do buffer sem uma nova hipótese de ingestão não é justificado: os ensaios anteriores com teto 60 ms ficaram instáveis, e o teto 100 ms não melhorou a referência ([resultados sintéticos](synthetic_latency_profile_comparison_2026-12-06.md)).
- As duas rodadas RTSP/RTP-TCP também não melhoraram o p95 e elevaram o buffer do player; isso descarta somente essa variante testada, não toda configuração possível de transporte RTSP ([comparação RTSP/SRT](rtsp_media3_input_comparison_0.10.4_2026-12-06.md)).
- O transporte de mídia continua SRT. O LocalSend segue útil somente como referência para descoberta/pareamento; sua API HTTP(S) de arquivos não atende ao fluxo contínuo de quadros.

## Próxima prova técnica

1. Executar a captura sintética PC → NX809J → PC com o APK 0.10.5 e conferir `android_pc_clock_correlation.csv` sob streaming.
2. Preservar essa execução como referência SRT `ProgressiveMediaSource`.
3. Criar um protótipo isolado para a entrada SRT que exponha uma janela live verdadeira e limite/descarta amostras vencidas antes que a fila se acumule. Uma implementação customizada de `MediaSource`/`MediaPeriod` com fila de amostras limitada é uma hipótese, não uma decisão já validada.
4. Comparar os dois caminhos no mesmo aparelho, emissor, resolução, FPS, bitrate e rede. Exigir idade p50/p95, FPS, descartes, RTT/fila SRT, buffer do player, CPU/memória, erros e retomada. Só promover o protótipo se reduzir a idade sem instabilidade e ainda retornar quadros corretos ao OBS.

Esta auditoria é documental. Não alterou o APK, não iniciou streaming e não conclui `SPIKE-02`, `SPIKE-04` nem qualquer caixa do checklist. O total permanece **10/87**; a meta física p95 ≤250 ms continua aberta.
