# Round-trip físico S600L no Android 0.10.13 — 2026-12-06

## Configuração

- EMEET SmartCam S600L conectada por USB somente ao PC; dispositivo DirectShow local `cam-51918c6ee6c5`.
- REDMAGIC 11 Pro / NX809J desbloqueado, Android 16/API 36, app debug `0.10.13` (`versionCode=41`).
- 1280×720 a 30 FPS, rotação no PC 0°, SRT configurado em 30 ms por perna.
- O PC iniciou a captura DirectShow e recebeu a volta H.264 num receptor FFmpeg de diagnóstico.
- O marcador de latência foi sobreposto apenas em memória. Áudio e vídeo foram descartados; nenhum arquivo de mídia foi criado.

## Resultado

| Medida | Resultado |
| --- | ---: |
| Quadros decodificados no PC | 951 em 31,15 s (~30,50 FPS) |
| IDs de marcador fonte/retorno pareados | 950 |
| Saída H.264 na resolução pedida | Sim, 1280×720 |
| Entrada Android 1280×720 | Confirmada |
| Saída Android aberta/em streaming | Sim / sim |
| Perda, retransmissão e descarte SRT | 0 / 0 / 0 nas amostras de entrada e saída |
| RTT SRT p50/p95 — entrada | 5,74 / 26,34 ms |
| Fila SRT p50/p95 — entrada | 12 / 119 ms |
| RTT SRT p50/p95 — saída | 6,11 / 14,94 ms |
| Fila SRT p50/p95 — saída | 1 / 35 ms |
| Idade pós-DirectShow p50/p95 — sessão completa | 356,0 / 788,6 ms |
| Idade p50/p95 — janela estável de 8–24 s | 351,7 / 500,5 ms |
| Variação absoluta quadro a quadro p50/p95 | 7,67 / 32,01 ms |
| Incerteza conservadora da calibração PC↔Android | ≤10,34 ms |

O primeiro quadro retornou 7,4 s depois do início do app. O p95 de idade não atingiu o requisito do projeto de 250 ms; mesmo a janela estável ficou em 500,5 ms. A variação quadro a quadro é da cadeia completa, não jitter exclusivo da rede. As filas/RTTs baixos e os contadores SRT sem perda não explicam sozinhos a idade observada.

## Limite desta execução

Este ensaio confirma o caminho físico S600L → Android → receptor no PC para o app 0.10.13, mas não passou pelo OBS. A tentativa separada de criar uma cena temporária no OBS 33.0.3 expirou no pedido WebSocket `CreateScene`, após autenticação; o harness abortou antes de iniciar a webcam. Nenhum resultado de captura foi obtido nessa tentativa. A integração atual com OBS precisa ser repetida depois de corrigir esse RPC.

## Artefatos locais

Os CSVs e logs de diagnóstico ficaram em `%TEMP%\snapdragon-physical-camera-f9ceed92ff3d40ebaac2637740f6a134`; contêm métricas e telemetria, não imagens ou áudio. Não foram publicados.
