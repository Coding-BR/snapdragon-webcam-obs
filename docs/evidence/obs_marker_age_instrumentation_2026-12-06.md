# Idade de quadro no OBS — medição física — 2026-12-06

## Instrumentação

`tools/obs_synthetic_roundtrip.ps1 -MeasureFrameAge` executa o round-trip físico e coloca um marcador binário temporário de 16 bits sobre o vídeo da S600L depois da captura DirectShow. O marcador e a imagem permanecem em memória.

O agente lê o timestamp `start` da entrada DirectShow e o `pts_time` de cada quadro no `showinfo`. Calcula o horário de origem em QPC pela soma `start + pts_time`, convertida por `Stopwatch.Frequency`. Também registra separadamente o QPC em que o PowerShell recebeu a linha do FFmpeg. Assim, a fila do logger não é confundida com a idade do quadro. Nas rodadas pareadas, o atraso de observação do logger foi p50/p95 de aproximadamente **114/173 ms**.

O harness solicita screenshots do source temporário do OBS a 640×360, lê somente o ID do marcador em memória e elimina IDs repetidos. O horário de criação do screenshot fica delimitado pelo início e pelo recebimento do RPC WebSocket. Nenhum screenshot é gravado. O CSV local em `%TEMP%` contém IDs temporários e métricas, incluindo a idade delimitada, o RPC e o atraso do logger.

## Resultado de referência

- S600L ligada somente ao PC por USB; NX809J com app debug **0.10.13** (`versionCode=41`); fonte 1280×720/30; OBS **33.0.3**, obs-websocket **5.7.6**; SRT configurado em 30 ms por perna; sessão de 45 s.
- A execução de referência corrigida manteve `OBS_MEDIA_STATE_PLAYING`, cerca de 30 FPS e confirmou entrada Android 1280×720, submissões ao encoder/prévia e saída SRT aberta/em streaming; pareou **115 IDs de quadro distintos** entre a fonte e o OBS. Uma captura preliminar usava a hora de leitura do log como timestamp de origem e foi descartada para percentis; sua conclusão de latência foi substituída pela medição PTS/QPC abaixo.
- Idade PTS na referência: no início do pedido de screenshot p50/p95 **943,2/1.020,0 ms**; no recebimento da resposta, **1.042,2/1.119,5 ms**. O intervalo contém o instante do snapshot. O RPC WebSocket p50/p95 foi **97,0/130,6 ms**.
- Telemetria Android na referência: buffer do player p50/p95 **114/133 ms**; RTT SRT de entrada/saída p95 **5,19/5,10 ms**; fila SRT p95 **11/1 ms**; zero perda, retransmissão ou descarte observados.

## Experimentos temporários no OBS

- `ffmpeg_options=fflags=nobuffer`: o round-trip continuou ativo, com 115 IDs pareados. Idade no início do pedido p50/p95 **985,2/1.046,7 ms**; no recebimento **1.145,7/1.239,3 ms**. Não houve redução mensurável em relação à referência. A opção não foi incorporada ao perfil padrão.
- `hw_decode=true` na fonte Media Source, em AMD Radeon Graphics: o log do OBS confirmou `is_hw_decoding: yes`; o round-trip continuou ativo, com 109 IDs pareados. Idade no início do pedido p50/p95 **996,1/1.049,8 ms**; no recebimento **1.179,7/1.258,5 ms**. Também não houve ganho. A configuração foi somente temporária e a cena foi removida.

Os limites superiores variam com o custo do RPC e não devem ser tratados como a idade exata do quadro. O limite do início do pedido é a estimativa conservadora mais útil para comparação; mesmo ela permanece muito acima da meta p95 ≤250 ms. Os testes não isolam qual etapa adiciona o atraso entre a captura e a imagem apresentada no OBS.

## Validações, limites e privacidade

- PowerShell AST parse e `git diff --check` passaram.
- O decodificador do marcador recuperou `42330` de um PNG 640×360 criado e lido inteiramente em memória.
- Todas as rodadas físicas confirmaram 1280×720/30 e o caminho PC → NX809J → OBS. As variações temporárias do OBS não foram aplicadas a cenas permanentes.
- Uma tentativa de idade somente sintética foi excluída: o PTS da fonte lavfi não tinha uma âncora de relógio comum validada. `-MeasureFrameAge` continua exigindo a webcam física e não publica percentis sintéticos com essa origem temporal.
- O marcador começa depois da captura DirectShow, portanto a medição não inclui exposição do sensor. É uma amostragem de IDs únicos, não uma leitura de todos os quadros. A origem temporal vem do timestamp da entrada DirectShow mapeado ao relógio monotônico do PC.
- Não houve gravação de vídeo ou áudio, nem arquivo de screenshot. CSV e logs completos ficaram somente no `%TEMP%` local; o repositório contém apenas este resumo agregado.
- A idade acima da meta continua aberta. Nenhum item do checklist foi marcado; total permanece **10/87**.

## Próximo passo

Instrumentar a idade nos estágios do app Android e comparar o mesmo perfil físico com o receptor FFmpeg, para determinar se o atraso alto entra antes do callback Media3, acumula no player/EGL/encoder ou aparece na ingestão/apresentação do OBS. Manter SRT 30 ms por perna e o perfil OBS de referência até um ensaio isolado provar melhora.
