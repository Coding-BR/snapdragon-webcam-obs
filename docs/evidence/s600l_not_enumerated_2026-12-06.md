# Estado da S600L no Windows — 2026-12-06

## Verificações

- `tools/pc_agent.ps1 -Mode devices` listou `cam-288c7b1b6ef0` — `EMEET STUDIO Virtual Camera` — e `cam-e8d6f8af33c9` — `OBS Virtual Camera`.
- FFmpeg/DirectShow mostrou a câmera virtual EMEET e seu áudio virtual; `EMEET SmartCam S600L` física não apareceu.
- `Get-PnpDevice -PresentOnly` mostrou `EMEET Virtual Camera` como `ROOT\MEDIA\0000` e o endpoint de áudio virtual. Não mostrou o dispositivo físico previamente identificado como VID `328F` / PID `00EF`.
- Nenhum ID físico foi selecionado e nenhum fluxo de câmera foi aberto. O harness físico foi localizado e verifica que o NX809J está desbloqueado, exige a versão Android instalada correspondente ao build e descarta quadros/áudio sem salvar mídia.

## Estado

Não foi possível repetir o round-trip físico nesta sessão porque o Windows não enumera a S600L. O ID físico histórico `cam-51918c6ee6c5` não está presente na enumeração atual. Os round-trips físicos anteriores permanecem evidência histórica; esta verificação não os invalida. Nenhuma tarefa do checklist foi marcada; total **10/87**. Depois que a câmera reaparecer em DirectShow, executar `tools/measure_physical_camera_roundtrip.ps1` com a S600L ligada somente ao PC.
