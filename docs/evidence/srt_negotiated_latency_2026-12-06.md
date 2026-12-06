# Latência negociada e TSBPD do SRT — 2026-12-06

## Auditoria do valor solicitado

A entrada SRT do app usa `latency=30000` na URL, unidade em microssegundos. O `SrtDataSource` transforma isso em `latencyInMs=30` e força o modo `LIVE`. No `srtdroid` 1.10.1, `SrtUrl.preApplyTo()` configura primeiro `TRANSTYPE` e depois `SockOpt.LATENCY`; a enumeração da biblioteca descreve essa opção como gravação simultânea de `RCVLATENCY` e `PEERLATENCY`. Portanto, a configuração atual não deixa simplesmente o padrão de 120 ms ativo sem alteração. O protocolo negocia cada direção usando o maior valor entre a latência de recepção local e o mínimo pedido pelo peer.

Isso ainda não substituía uma leitura do valor efetivamente negociado no socket durante a sessão. O app agora registra, após a conexão, o valor solicitado pela URL e os valores retornados por `SockOpt.RCVLATENCY` e `SockOpt.PEERLATENCY`. Também expõe `Stats.msRcvTsbPdDelay`/`msSndTsbPdDelay` como `tsbpd_delay_ms`, mantendo `buffer_ms` como métrica separada da fila SRT. A latência não foi reduzida nem outro parâmetro de transporte foi alterado.

O harness Windows também foi atualizado para preservar `requested_latency_ms`, `negotiated_receiver_latency_ms`, `negotiated_peer_latency_ms` e `tsbpd_delay_ms` em colunas explícitas no `android_pc_clock_correlation.csv`, e TSBPD em `srt_link_samples.csv`. Os resumos por direção incluem p50/p95 do atraso TSBPD. Um smoke test no Windows PowerShell 5.1 com eventos artificiais confirmou que pedido, negociação, TSBPD, fila e idade correlacionada chegam às duas saídas CSV; uma execução curta sem amostra de variação RTT também termina normalmente.

## Como interpretar após uma execução

- `requested_latency_ms` é o pedido produzido a partir da URL local.
- `negotiated_receiver_latency_ms` deve ser comparado com o pedido e com a configuração do emissor; é o atraso de recepção usado pelo socket conectado.
- `tsbpd_delay_ms` vem das estatísticas do socket; `buffer_ms` representa a duração dos dados na fila de envio/recepção.
- `player_buffered_duration_ms`, idade dos quadros e fila SRT continuam métricas diferentes. Proximidade temporal entre elas não prova causalidade.

O NX809J está atualmente bloqueado/em Doze. O build pode ser preparado, mas a nova telemetria precisa ser lida numa sessão desbloqueada com fonte sintética antes de interpretar o atraso. Depois, repetir com a EMEET S600L ligada exclusivamente ao PC. Nenhum fluxo de câmera foi iniciado nesta auditoria.

## Fontes primárias

- [`SrtUrl` do srtdroid 1.10.1: conversão e aplicação das opções](https://github.com/ThibaultBee/srtdroid/blob/1.10.1/srtdroid-core/src/main/java/io/github/thibaultbee/srtdroid/core/models/SrtUrl.kt#L121-L160) e [`preApplyTo`](https://github.com/ThibaultBee/srtdroid/blob/1.10.1/srtdroid-core/src/main/java/io/github/thibaultbee/srtdroid/core/models/SrtUrl.kt#L412-L438).
- [`SockOpt.LATENCY`, `RCVLATENCY` e `PEERLATENCY` no srtdroid 1.10.1](https://github.com/ThibaultBee/srtdroid/blob/1.10.1/srtdroid-core/src/main/java/io/github/thibaultbee/srtdroid/core/enums/SockOpt.kt#L126-L224).
- [Documentação SRT de `SRTO_RCVLATENCY`](https://github.com/Haivision/srt/blob/master/docs/API/API-socket-options.md#srto_rcvlatency), que explica a negociação e a leitura do valor após o handshake.
- [Documentação SRT de `msRcvTsbPdDelay` e `msRcvBuf`](https://github.com/Haivision/srt/blob/master/docs/API/statistics.md).
