# Diagnóstico de catch-up e perfis SRT — Android 0.10.9 — 2026-12-06

## Método

O NX809J recebeu o build debug 0.10.9 e ficou na mesma LAN do PC. O agente gerou somente vídeo sintético 1920×1080@30, com bitrate-alvo de 8 Mb/s; o telefone decodificou e devolveu H.264 por SRT ao PC. Cada medição durou 30 s depois do primeiro quadro de retorno. A S600L não foi aberta; nenhum áudio, tela ou arquivo de mídia foi capturado/salvo.

A versão 0.10.9 preserva `player_speed` e os buffers em cada amostra do player. O arquivo diagnóstico debug passou de 64 KiB para 512 KiB, evitando que o ensaio curto apague o começo da sessão. Os percentis de idade usam os marcadores de quadro PC→Android→PC e o relógio QPC do mesmo PC; a calibração PC↔Android é usada apenas para alinhar diagnósticos internos.

## Resultados

| SRT solicitado por perna | Quadros pareados | Idade p50/p95 | Variação absoluta da idade p95 | RTT de entrada p95 | Fila de entrada p95 | Perdas/descartes de entrada | Observação |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| 30 ms | 910 | 312,5/331,9 ms | 18,33 ms | 6,53 ms | 89 ms | 0/0 | Velocidade 1,10× e 1,05× no início; depois 1,00×. Buffer do player caiu de 580 para 82 ms e ficou geralmente entre 110–140 ms após a estabilização. |
| 20 ms, rodada 1 | 911 | 296,3/322,3 ms | 19,77 ms | 10,27 ms | 96 ms | 1/1 | Um incremento de perda/descarte; sem retransmissão. Idade ficou perto de 295–300 ms após a janela inicial. |
| 25 ms | 912 amostras; 883 IDs distintos | 295,2/517,3 ms | 22,68 ms | 8,94 ms | 72 ms | 4/4 | Pico máximo de idade 1.709,2 ms e excursão de p95 acima de 1,6 s em uma janela; sem retransmissões. |
| 20 ms, repetição | 906 | 293,2/325,0 ms | 21,33 ms | 7,65 ms | 63 ms | 0/0 | A idade p50 subiu de 278,9 ms na janela inicial para 320,1 ms no final. EWMA de variação entre amostras de RTT de 1 s teve p95 81,17 ms; não é jitter de pacote. |

TSBPD acompanhou o valor solicitado em ambas as direções. Nas duas sessões de 20 ms, o RTT p95 de saída foi 14,06 e 8,58 ms; os contadores de perda/descartes de saída foram zero. A calibração de relógio PC↔Android permaneceu válida, com incerteza conservadora abaixo de 11 ms.

## Interpretação

- O catch-up reduz o buffer inicial, mas o fluxo continua com idade próxima de 300–330 ms depois de o buffer reportado cair para ~110–140 ms. Portanto, o buffer progressivo contribui para o arranque, mas não explica sozinho o atraso estável.
- 20 ms melhorou o p95 em 7–10 ms nesta amostra contra 30 ms, sem melhora consistente entre as duas repetições. Uma repetição teve um pacote perdido/descartado e a outra mostrou aumento gradual da idade. A diferença observada não justifica reduzir o padrão nem prova que 20 ms seja melhor em outras sessões.
- 25 ms foi instável nesta rodada, com quatro incrementos de perda/descarte e um pico de 1,7 s; deve permanecer fora do perfil recomendado.
- Manter 30 ms por perna como padrão. 20 e 25 ms continuam apenas perfis experimentais. Nenhum atingiu a meta p95 ≤250 ms.
- Não há sinal de saturação do Wi‑Fi a 8–9 Mb/s nestas sessões, mas elas não medem a capacidade máxima do enlace. As medições não usaram a webcam física nem validam exposição, captura DirectShow ou apresentação no OBS.

## Próximo diagnóstico

Instrumentar, apenas no build debug, o `VideoFrameMetadataListener` do Media3 para registrar amostras de PTS, `releaseTimeNs` e relógio monotônico no ponto de renderização. O listener oficial é chamado para quadros prestes a ser renderizados e fornece o tempo de apresentação e o horário de liberação previsto ([API Media3](https://developer.android.com/reference/androidx/media3/exoplayer/video/VideoFrameMetadataListener)). Relacionar essa linha temporal aos PTS/QPC da fonte sintética e à idade no retorno; validar primeiro que a correspondência de PTS é estável. Não mudar o caminho de mídia nem descartar pacotes/quadros com base apenas no contador de buffer.

Nenhuma tarefa do checklist foi marcada. O total permanece **10/87**.
