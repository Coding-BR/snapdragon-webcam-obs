# Sonda SRT Android → OBS — 2026-12-02

## Ambiente e fluxo

- Telefone: REDMAGIC 11 Pro / NX809J, Android 16 (API 36), Snapdragon Webcam Lab debug 0.8.2.
- PC: OBS Studio 33.0.3; FFmpeg 9.1.
- Fonte sintética: H.264/AAC, 1280×720, 30 FPS, duração configurada de 18 s; FFmpeg concluiu 540 quadros.
- Ida: FFmpeg no PC → SRT caller → app Android listener na porta 38827.
- Volta: app Android → SRT caller → entrada `ffmpeg_source` do OBS listener na porta 38828.

## Resultado observado

- O OBS criou a entrada na cena temporária e a API informou `videoActive=true` e `videoShowing=true` em duas consultas separadas por cerca de dois segundos.
- As estatísticas globais do OBS durante a amostra indicaram aproximadamente 30 FPS, `outputSkippedFrames=0` e `renderSkippedFrames=26`. Esses valores são globais do OBS, não métricas isoladas da fonte.
- `srt_diagnostics.log` registrou o autoinício da saída Android, `output_open=true`, `output_streaming=true` e submissões de quadros 1280×720 ao encoder. O maior contador visto nessa sessão foi 480 quadros decodificados e submetidos.
- Mais tarde, o mesmo log registrou `output_open=false` e `output_streaming=false`, embora a fonte sintética ainda estivesse em execução. A duração contínua da volta não ficou provada.

## Conclusão e próximos critérios

Este ensaio confirma uma sonda funcional até uma fonte temporária ativa no OBS, mas não encerra `SPIKE-04`. Ainda faltam confirmar vídeo contínuo durante todo o ensaio, resolução/FPS medidos na fonte OBS, timestamps ponta a ponta, áudio e recuperação após queda de rede. Nenhuma captura de tela foi feita.

A cena e a fonte de teste foram removidas; a cena anterior foi restaurada. O WebSocket temporário foi desligado e a configuração original do OBS foi restaurada (porta 4455, autenticação ligada). O `stay-on` USB voltou a desligado. Não houve alteração no firewall.
