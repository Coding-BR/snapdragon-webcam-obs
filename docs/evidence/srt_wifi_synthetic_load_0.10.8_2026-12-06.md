# SRT no Wi‑Fi sob carga sintética — Android 0.10.8 — 2026-12-06

## Método

O PC e o NX809J ficaram na mesma LAN. O Android 0.10.8 recebeu vídeo sintético do emissor SRT no PC e devolveu H.264 ao mesmo PC. Cada janela durou 30 s depois do primeiro quadro de retorno; a latência SRT solicitada foi 30 ms por perna. Nenhuma webcam, áudio, tela ou arquivo de mídia foi usado. Os harnesses guardaram somente telemetria/CSV em `%TEMP%`.

O emissor usou `libx264`, 30 FPS e bitrate-alvo de 1.800 kb/s para os dois primeiros casos e 8.000 kb/s no terceiro. O agente informou o bitrate observado pelo socket Android, não uma medição independente da capacidade máxima do Wi‑Fi.

## Resultados

| Fonte sintética | Quadros pareados | Idade PC→Android→PC p50/p95 | Variação absoluta da idade p95 | SRT recebido/enviado p50 | RTT SRT p95 entrada/saída | Fila SRT p95 entrada/saída | Buffer do player p95 | Perdas/retransmissões descartes |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1280×720@30, 1.800 kb/s | 908 | 309,9/314,9 ms | 17,37 ms | 1,99/2,03 Mb/s | 5,38/5,12 ms | 12/1 ms | 327 ms | 0/0/0 |
| 1920×1080@30, 1.800 kb/s | 907 | 348,7/399,0 ms | 26,37 ms | 1,91/2,04 Mb/s | 12,71/13,86 ms | 17/34 ms | 473 ms | 0/0/0 |
| 1920×1080@30, 8.000 kb/s | 906 | 323,9/348,1 ms | 25,73 ms | 8,61/2,03 Mb/s | 10,99/10,00 ms | 75/1 ms | 311 ms | 0/0/0 |

O TSBPD reportado permaneceu em 30 ms nas duas direções. Os três ensaios mantiveram a janela aproximada de 30 FPS. A calibração PC↔Android foi válida em cada rodada, com incerteza conservadora de aproximadamente 9–10 ms.

## Interpretação e limites

- A entrada de 8,61 Mb/s não mostrou perdas, retransmissões ou descartes; RTT SRT p95 foi 10,99 ms e a fila de socket p95 foi 75 ms. Isso não indica saturação do Wi‑Fi nessa carga, mas não mede o throughput máximo do enlace.
- Nenhum ensaio atingiu a meta de idade p95 ≤250 ms. O player reportou p95 de 311–473 ms, enquanto `LoadControl` ficou perto de 116–119 ms. O buffer progressivo é um candidato importante para investigação; a correlação não prova que ele cause todo o atraso.
- Aumentar o bitrate de 1,8 para 8 Mb/s não aumentou a idade ponta a ponta nesta amostra; os resultados entre janelas variaram e não isolam a contribuição da rede, do decoder, EGL ou encoder.
- A variação absoluta entre idades de quadros cobre o pipeline inteiro. A EWMA de RTT do relatório também não é jitter de pacotes.
- Uma tentativa física 1920×1080@30 não chegou à janela: o DirectShow informou que a S600L estava ocupada por outro programa. Não encerramos esse processo. A webcam permaneceu conectada somente ao PC.

## Alterações nos harnesses

`measure_synthetic_roundtrip_latency.ps1` agora aceita dimensões, FPS e `VideoBitrateKbps`; `pc_agent.ps1` aceita o mesmo limite de bitrate, com 1.800 kb/s como padrão. O medidor físico também deixou de abortar quando `adb am start` escreve um aviso no stderr com código de saída zero. Os scripts não mudam regras do Firewall nem guardam mídia.

## Próximo passo

Investigar a fila/atualização da fonte SRT no Android (`SPIKE-02`) e reduzir a idade dos quadros sem descartar frames recentes ou degradar reconexão. Depois repetir o perfil sintético e fazer o round-trip físico quando a S600L estiver livre. Manter a medição física separada da sintética.
