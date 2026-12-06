# Latência e variação SRT no NX809J 0.10.3 — 2026-12-06

## Configuração

- Snapdragon Webcam Lab 0.10.3 (`versionCode=31`), NX809J/API 36.
- EMEET S600L por USB somente no PC; captura DirectShow MJPEG 1280×720 a 30 FPS, rotação 0°.
- Controle sintético: fonte H.264 1280×720/30 no PC, sem usar a webcam.
- Entrada e retorno por SRT, 30 ms solicitados em cada perna. O medidor abre o receptor SRT no PC com `+nobuffer` e `low_delay`.
- NX809J no Wi‑Fi 5 GHz, 5745 MHz/canal 149, RSSI −26 dBm e link rate negociado de 866 Mb/s. Link rate não representa throughput real; a taxa de mídia observada ficou perto de 2 Mb/s.
- A janela de medição começa no primeiro quadro retornado. A origem e o retorno são correlacionados por um marcador visual temporário de 16 bits, lido apenas num recorte em memória. Não são salvos vídeo, áudio, imagem ou captura de tela.

## Resultados

| Cenário | Amostras pareadas | FPS recebido | Idade p50/p95 | Máximo | Variação absoluta da idade p50/p95 |
| --- | ---: | ---: | ---: | ---: | ---: |
| S600L física, ensaio 1, 30 s | 910 | 29,81 | 306,8/424,2 ms | 509,3 ms | 3,32/24,01 ms |
| S600L física, ensaio 2, 30 s | 932 | 29,42 | 310,3/625,2 ms | 912,5 ms | 8,94/53,07 ms |
| Fonte sintética, 30 s | 916 | ~30 | 310,5/329,6 ms | 594,0 ms | 4,81/24,74 ms |

A idade física começa depois do filtro DirectShow. Inclui a codificação restante no PC, as duas pernas SRT, decodificação/composição/encode no Android e decodificação do retorno no PC. Não inclui exposição do sensor. A variação absoluta `abs(age[n] - age[n-1])` pertence ao pipeline inteiro; não é jitter de pacotes.

### Estatísticas SRT e player

| Cenário | RTT entrada p50/p95 | RTT saída p50/p95 | Fila SRT entrada p50/p95 | Fila SRT saída p50/p95 | Buffer player p50/p95 | Perdas/retransmissões/descartes |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Física 1 | 4,82/20,77 ms | 4,65/8,74 ms | 3/16 ms | 1/1 ms | 117/232 ms | 0/0/0 |
| Física 2 | 5,43/38,13 ms | 5,80/42,51 ms | 8/58 ms | 1/1 ms | 138/463 ms | 0/0/0 |
| Sintética 30 s | 5,30/9,95 ms | 6,21/10,83 ms | 8/16 ms | 1/1 ms | 126/417 ms | 0/0/0 |

O LoadControl Android ficou p50/p95 112/118 ms no primeiro ensaio físico, 116/119 ms no segundo e 112/119 ms no sintético. No segundo ensaio físico, os intervalos de idade pós-retorno foram:

| Janela após o primeiro retorno | Idade p50/p95 |
| --- | ---: |
| 0–4 s | 291,2/321,9 ms |
| 4–8 s | 314,6/335,1 ms |
| 8–12 s | 309,7/325,1 ms |
| 12–16 s | 305,4/321,7 ms |
| 16–20 s | 297,0/311,0 ms |
| 20–24 s | 337,1/559,8 ms |
| 24–28 s | 553,5/870,0 ms |
| 28–32 s | 525,3/649,2 ms |

Uma correlação aproximada dos eventos locais do telefone ao primeiro envio do encoder mostrou RTT p95 de entrada/saída em torno de 38/29 ms, filas máximas de 226/67 ms e buffer do player de 410–463 ms perto do período tardio. Os contadores de perda, retransmissão e descarte ficaram zerados. O alinhamento não usa relógios monotônicos sincronizados entre PC e telefone; trate esses intervalos como indicativos, não como causalidade comprovada.

O ensaio sintético de 30 s não teve uma elevação sustentada semelhante: p95 por janela entre 4 e 32 s variou de 314,3 a 334,9 ms, embora tenha ocorrido um quadro isolado com idade de 594 ms. O player reportou p95 de buffer de 417 ms. Isso mostra que `totalBufferedDuration` sozinho não explica idade de quadro, e que a medição física precisa de mais repetições com correlação temporal precisa.

## Interpretação

O segundo ensaio físico mostra eventos de RTT/fila mais altos nas duas pernas e crescimento do buffer de reprodução junto com o aumento da idade, sem perda SRT. O controle sintético foi mais estável na mesma rede e build. Ainda não há evidência suficiente para atribuir a cauda a um único componente; a amostra sugere combinação de surtos no Wi‑Fi/SRT e buffering do `ProgressiveMediaSource`.

O player reporta `live=true`, `dynamic=false` e live offset indisponível para a entrada progressiva. A fila configurada pelo LoadControl ficou perto de 120 ms, mas `totalBufferedDuration` chegou a 463 ms. Não reduzir o LoadControl novamente com base apenas nesse contador: experimentos anteriores de teto menor pioraram o atraso ou provocaram erro/reconexão.

O `rtt_ms` é o RTT suavizado do SRT, não latência unidirecional. `rtt_variation_ewma_ms` compara amostras de RTT suavizado, uma vez por segundo; não é jitter de pacotes. O primeiro RTT de entrada no ensaio físico 2 foi 100 ms e elevou esse EWMA de partida. Para encontrar jitter de mídia, use a variação de idade medida pelo PC e mantenha separados os contadores do enlace e as filas do player.

## Ferramentas e reprodutibilidade

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\measure_synthetic_roundtrip_latency.ps1 `
  -PcAddress 'IP_PRIVADO_DO_PC' -Serial 'SERIAL_ADB' -DurationSeconds 30 -LatencyMilliseconds 30

powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\measure_physical_camera_roundtrip.ps1 `
  -PcAddress 'IP_PRIVADO_DO_PC' -Serial 'SERIAL_ADB' -DeviceId 'cam-ID' `
  -DurationSeconds 30 -LatencyMilliseconds 30
```

Os dois scripts validam que o telefone está desbloqueado. O físico mantém a S600L conectada somente ao PC e restaura `stay_on_while_plugged_in`; ambos encerram seus processos ao sair. O harness sintético agora inicia a janela no primeiro quadro de retorno e mantém a fonte ativa até o fim. Os CSVs, logs do Android e trace do PC ficam em `%TEMP%`; nenhum arquivo de mídia é criado.

No próximo ensaio, manter 30 ms como referência, registrar estatísticas por janelas sincronizadas com os quadros de retorno, repetir a captura física e comparar perfis SRT de forma controlada. Não mudar transporte nem marcar `HW-04`/`SPIKE-04` até p95 ≤250 ms e os critérios completos serem demonstrados.
