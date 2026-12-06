# Enumeração do endpoint de áudio da EMEET S600L

Data: 2026-12-06
Host: Windows, FFmpeg 9.1, DirectShow
Escopo: enumeração de endpoint e formatos; sem captura de áudio

## Resultado

`ffmpeg -hide_banner -list_devices true -f dshow -i dummy` enumerou:

- `Microfone (EMEET SmartCam S600L)` (audio)
- `EMEET Virtual Audio (EMEET Virtual Camera)` (audio)
- `Microphone Array (AMD Audio Device)` (audio)

Para o endpoint com nome da S600L, `ffmpeg -hide_banner -list_options true -f dshow -i 'audio=Microfone (EMEET SmartCam S600L)'` anunciou um pin `Capture` e estes media types:

| Bits | Canais | Taxas anunciadas |
| ---: | --- | --- |
| 16 | 1, 2 | 8, 11,025, 22,05, 32, 44,1, 48 e 96 kHz |
| 8 | 1, 2 | 8, 11,025, 22,05 e 44,1 kHz |

O FFmpeg reportou `Error opening input file` depois de imprimir a lista de opções. Isso é a saída do modo de enumeração sem início de captura; não foram lidas amostras de áudio.

## Limites

O nome DirectShow e a lista de formatos mostram um endpoint que o Windows associa à S600L; não provam a taxa efetivamente negociada, formato preferencial, qualidade de sinal, timestamps, latência, estabilidade ou sincronismo com o vídeo. Nenhum microfone foi aberto, nenhum som foi reproduzido e nenhum áudio foi gravado.

`WIN-07` e `SPIKE-06` permanecem abertos. Antes de concluir a rota, gerar um tom sintético no PC e testar compensação em uma rota local apropriada, ou obter autorização específica para uma captura curta do microfone, sem persistir áudio. Nenhuma tarefa do checklist foi marcada; total permanece 10/87.
