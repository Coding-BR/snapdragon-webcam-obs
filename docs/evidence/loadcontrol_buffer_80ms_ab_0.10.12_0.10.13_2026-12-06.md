# Experimento de teto do LoadControl — Android 0.10.12/0.10.13 — 2026-12-06

## Método

Comparação sequencial sintética, 30 s por execução, 1920×1080/30 FPS, 8.000 kb/s e SRT solicitado/negociado a 30 ms por perna. A variante 0.10.12 usou teto de buffer de 80 ms. A 0.10.13 restaurou o teto de 120 ms, que fica como padrão. A ordem não foi randomizada e a rede variou; a comparação serve para rejeitar uma piora clara, não para estimar um ganho causal exato.

O pacote 0.10.13 (`versionCode=41`) foi compilado e instalado no NX809J. Build debug SHA-256 `1E59C9E0882A02099975C9E02186C1680477223B9EAD2B17EFA3BB87F344B1A8`.

## Resultados

| Teto | Idade fonte→PC p50/p95 | Origem→callback p50/p95 | Callback→PC p50/p95 | Buffer Media3 p50/p95 | LoadControl p50/p95 | Fila SRT entrada p95 | BUFFERING→READY |
|---|---:|---:|---:|---:|---:|---:|---:|
| 80 ms (0.10.12) | 541,9/817,2 ms | 367,9/645,0 ms | 155,3/212,4 ms | 219/629 ms | 76/397 ms | 339 ms | 53 pares |
| 120 ms (0.10.13, restaurado) | 334,3/449,9 ms | 200,9/295,9 ms | 134,4/167,5 ms | 142/222 ms | 115/119 ms | 68 ms | 14 pares |

- As duas execuções retornaram aproximadamente 900 IDs cada e não registraram perda, retransmissão ou descarte SRT. O RTT p95 de entrada foi 18,14 ms no ensaio de 80 ms e 24,76 ms no de 120 ms.
- Os snapshots de buffer por callback usaram amostras com até 1,5 s de idade; os valores não são uma leitura instantânea de cada quadro.
- No teto de 80 ms, a fila SRT de entrada, os buffers medidos e as transições `BUFFERING→READY` aumentaram junto com a idade. No retorno ao teto de 120 ms, todos diminuíram. A diferença de fila também pode refletir variação da rede entre execuções, então não atribuímos toda a piora ao teto isoladamente.

## Decisão

Descartar 80 ms e manter **120 ms** como padrão. O perfil menor não reduziu o atraso e coincidiu com acúmulo maior na entrada SRT e mais transições de estado. O SRT permanece em 30 ms por perna. O p95 ainda excede a meta de 250 ms; repetir intercalando perfis em condições de rede estáveis antes de qualquer nova mudança.

Nenhuma webcam, áudio, captura de tela ou mídia gravada foi usada. Nenhuma tarefa do checklist foi marcada; total **10/87**. Os CSVs brutos ficam em `%TEMP%\snapdragon-latency-944dfa712ed145fe869330c73daeaf39` e `%TEMP%\snapdragon-latency-b098af565d084863bf8cc887cd62d5cc` nesta estação.
