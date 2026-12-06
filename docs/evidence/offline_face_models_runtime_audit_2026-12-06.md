# Auditoria do runtime facial sem telemetria — 2026-12-06

## Requisitos para adoção

- Inferência de vídeo no próprio NX809J, sem enviar quadros, landmarks ou métricas de uso para serviços externos.
- Modelo e runtime disponíveis sem downloads em tempo de execução; versões, licença e SHA-256 verificáveis.
- Resultados associados ao timestamp de origem e consumidos no compositor EGL sem liberar vídeo cru se a inferência falhar ou ficar vencida.
- Benchmark real de latência, FPS, CPU, memória e temperatura no NX809J antes de ativar o recurso por padrão.

## Opções avaliadas

| Opção | Evidência | Decisão |
| --- | --- | --- |
| MediaPipe Tasks Face Landmarker | Os termos oficiais dizem que as imagens são processadas no dispositivo e não enviadas, mas também dizem que métricas de desempenho/utilização são enviadas e que o SDK pode contatar servidores para atualizações/compatibilidade. A API pública examinada não oferece um setter documentado para o logger no-op. | Não usar enquanto a métrica externa estiver fora do requisito. Ver [privacidade do MediaPipe Tasks](https://developers.google.com/edge/mediapipe/solutions/privacy) e [auditoria anterior da API](mediapipe_tasks_privacy_audit_2026-12-06.md). |
| ML Kit Face Detection bundled | O modelo vem junto do app e fica disponível imediatamente/offline, mas os termos gerais de ML Kit ainda descrevem métricas de uso e contatos com servidores; bundling não é um modo de desligar isso. O pacote também fornece contornos apenas para o rosto mais proeminente, insuficiente por si só para a política de múltiplos rostos/fail-closed. | Não atende ao requisito de telemetria local. Fonte de empacotamento: [documentação Android](https://developers.google.com/ml-kit/vision/face-detection/android); privacidade: [termos oficiais](https://developers.google.com/ml-kit/terms). |
| Modelos TFLite oficiais sem Tasks | Os cartões de modelo do [BlazeFace short-range](https://storage.googleapis.com/mediapipe-assets/MediaPipe%20BlazeFace%20Model%20Card%20%28Short%20Range%29.pdf) e [MediaPipe Face Mesh](https://storage.googleapis.com/mediapipe-assets/Model%20Card%20MediaPipe%20Face%20Mesh%20V2.pdf) indicam Apache 2.0. O pipeline upstream combina detector e landmark model e mantém a ROI entre quadros ([grafo de referência](https://github.com/google-ai-edge/mediapipe/blob/master/mediapipe/modules/face_landmark/face_landmark_front_side_model_gpu.pbtxt)). | Melhor candidato para um protótipo com intérprete TFLite/LiteRT direto e assets bundled. A licença do cartão não substitui a verificação dos arquivos exatos, do runtime/delegate e dos avisos incluídos. |
| Repositório `face-ml` auditado antes | Código Apache-2.0, mas a origem/licença dos pesos não foi comprovada e os componentes estão antigos. | Não integrar; manter [auditoria preliminar](face_ml_candidate_audit_2026-12-06.md) como rejeição. |

## Limites técnicos

O cartão Face Mesh descreve o caso frontal de selfie; posição, escala, rotação, oclusão, pouca luz e movimento podem degradar a previsão. Logo, um resultado de landmark não equivale a uma máscara segura. O modo protegido precisa bloquear a saída até receber landmarks válidos e recentes, tratar perda/ambiguidade de todos os rostos e cobrir a imagem inteira quando detector, tracker, compositor ou encoder falhar.

O app atual recebe quadros em `SurfaceTexture` e mantém o caminho de vídeo em GPU/EGL. Alimentar um intérprete TFLite normalmente exige um tensor de entrada; copiar cada quadro completo para CPU pode aumentar latência e custo. O protótipo deve primeiro medir a forma de obter um recorte reduzido com timestamp, avaliar delegate disponível no aparelho e quantificar a cópia. Não inferir uso de GPU/NPU apenas pelo modelo do SoC.

## Próximos gates antes de aprovar

1. Obter os arquivos de modelo de uma origem oficial, guardar URLs/versionamento, bytes, SHA-256, model cards e `NOTICE`; verificar os operadores e formas de tensor com um verificador local.
2. Auditar runtime Android e dependências nativas, demonstrar ausência de clientes de telemetria/download e manter o processamento funcional offline.
3. Implementar prova isolada de detecção → landmarks com frames sintéticos e imagens de validação licenciadas, sem incorporar modelos faciais de origem incerta ao APK.
4. Integrar processamento assíncrono com prazo máximo e associação ao PTS; manter fail-closed para saída protegida.
5. Medir no NX809J e só então escolher CPU/GPU. A meta de streaming continua sendo avaliada em separado, pois o tempo de inferência não é a latência total.

## Resultado

Auditoria documental concluída; nenhum SDK/modelo foi adicionado, nenhum rosto foi processado e nenhuma tarefa do checklist foi marcada. `FACE-01` permanece aberto, total **10/87**.
