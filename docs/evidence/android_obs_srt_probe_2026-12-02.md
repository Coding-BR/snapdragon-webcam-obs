# Sonda SRT Android → OBS — 2026-12-02

## Ambiente e fluxo

- Telefone: REDMAGIC 11 Pro / NX809J, Android 16 (API 36), Snapdragon Webcam Lab debug 0.8.2.
- PC: OBS Studio 33.0.3; FFmpeg 9.1.
- Fonte sintética: H.264/AAC, 1280×720, 30 FPS, duração configurada de 18 s; FFmpeg concluiu 540 quadros.
- Ida: FFmpeg no PC → SRT caller → app Android listener na porta 38827.
- Volta: app Android → SRT caller → entrada `ffmpeg_source` do OBS listener na porta 38828.

## Resultado observado

- O OBS criou a entrada na cena temporária e a API informou `videoActive=true` e `videoShowing=true` em duas consultas separadas por cerca de dois segundos. Esses indicadores descrevem o estado/visibilidade da fonte; não são uma contagem de quadros decodificados.
- As estatísticas globais do OBS durante a amostra indicaram aproximadamente 30 FPS, `outputSkippedFrames=0` e `renderSkippedFrames=26`. Esses valores são globais do OBS, não métricas isoladas da fonte.
- `srt_diagnostics.log` registrou o autoinício da saída Android, `output_open=true`, `output_streaming=true` e submissões de quadros 1280×720 ao encoder. O maior contador visto nessa sessão foi 480 quadros decodificados e submetidos.
- A rotina de limpeza removeu a cena/fonte OBS temporária antes do fim dos 18 s da fonte sintética. Cerca de 2,5 s depois, o app registrou `output_open=false` e `output_streaming=false`; isso coincide com o encerramento induzido da sessão e não caracteriza, por si só, falha espontânea. O teste não manteve a cena OBS ativa até o fim do fluxo.

## Conclusão e próximos critérios

Este ensaio confirmou a conexão de saída ativa enquanto a fonte temporária estava na cena e registrou a fonte como ativa/visível via OBS WebSocket, mas não coletou uma contagem de quadros decodificados no OBS e não encerra `SPIKE-04`. A cena foi removida antes do término do fluxo de 18 s; é necessário repetir mantendo o receptor ativo durante toda a execução. Ainda faltam confirmar resolução/FPS medidos na fonte OBS, timestamps ponta a ponta, áudio e recuperação após queda de rede. Nenhuma captura de tela foi feita.

A cena e a fonte de teste foram removidas; a cena anterior foi restaurada. O WebSocket temporário foi desligado e a configuração original do OBS foi restaurada (porta 4455, autenticação ligada). O `stay-on` USB voltou a desligado. Não houve alteração no firewall.
