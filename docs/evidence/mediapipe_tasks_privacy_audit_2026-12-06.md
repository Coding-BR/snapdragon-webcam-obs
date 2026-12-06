# Auditoria de privacidade do MediaPipe Tasks — Android

Data: 2026-12-06  
Escopo: avaliar `FaceLandmarker` para rastreamento local; nenhum SDK foi adicionado e nenhum quadro facial foi processado nesta auditoria.

## Fontes oficiais

- O [aviso de privacidade do MediaPipe Tasks](https://developers.google.com/edge/mediapipe/solutions/privacy) diz que os dados de entrada são processados no dispositivo e não enviados aos servidores Google. O mesmo aviso diz que métricas de desempenho e utilização das APIs são enviadas ao Google e atribui ao desenvolvedor a responsabilidade de obter consentimento informado quando exigido.
- A API pública inclui `TasksStatsDummyLogger`, descrito como logger no-op ([referência Java](https://developers.google.com/edge/api/mediapipe/java/com/google/mediapipe/tasks/core/logging/TasksStatsDummyLogger)).
- A referência pública do [FaceLandmarkerOptions.Builder](https://developers.google.com/edge/api/mediapipe/java/com/google/mediapipe/tasks/vision/facelandmarker/FaceLandmarker.FaceLandmarkerOptions.Builder) lista opções de modelo, modo, listeners e confiança, mas não documenta um setter para fornecer o logger no-op.

## Decisão para este projeto

O SDK mantém a inferência dos quadros no telefone, mas o envio de métricas externas não satisfaz a regra atual de manter mídia e métricas localmente. A existência do logger no-op, sozinha, não comprova que `FaceLandmarker` permita usá-lo nem desative a telemetria. Portanto, não integrar `tasks-vision` sob a promessa de operação totalmente local enquanto esse caminho não for verificado na versão Android exata.

Antes de reavaliar, fixar a versão e hash do artefato, inspecionar seu código/fábrica de logger e demonstrar uma configuração suportada que não inicialize envio de métricas. Se não houver opção suportada, usar um runtime/modelo local sem telemetria Tasks ou revisar formalmente o requisito de privacidade antes de qualquer exceção. A etapa de face tracking permanece aberta.

Esta foi uma auditoria de documentação e API pública; não houve teste de tráfego de rede nem alegação de ausência total de conexões do SDK.
