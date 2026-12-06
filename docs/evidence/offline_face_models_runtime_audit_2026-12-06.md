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

## Artefato oficial verificado

O bundle oficial [Face Landmarker float16/1](https://storage.googleapis.com/mediapipe-models/face_landmarker/face_landmarker/float16/1/face_landmarker.task) tem 3.758.596 bytes e SHA-256 `64184e229b263107bc2b804c6625db1341ff2bb731874b0bcc2fe6544e0bc9ff`. O script [fetch_face_landmarker_models.ps1](../../tools/fetch_face_landmarker_models.ps1) baixa o bundle para `%TEMP%`, valida tamanho, hash, conjunto exato de membros e hash/tamanho de cada membro antes de extrair qualquer modelo. Ele extrai somente os três arquivos `.tflite` para [models/face_landmarker_float16_1](../../models/face_landmarker_float16_1), verifica idempotentemente os arquivos já existentes e grava o manifesto. Os arquivos versionados são conferidos abaixo:

| Membro | Bytes | SHA-256 |
| --- | ---: | --- |
| `face_detector.tflite` | 229.746 | `b4578f35940bf5a1a655214a1cce5cab13eba73c1297cd78e1a04c2380b0152f` |
| `face_landmarks_detector.tflite` | 2.553.590 | `c7d54204ce0448474c7f3fa9af494787c0965cbdd6f20fc72867e43046bd43d5` |
| `face_blendshapes.tflite` | 955.312 | `4f36dded049db18d76048567439b2a7f58f1daabc00d78bfe8f3ad396a2d2082` |
| `geometry_pipeline_metadata_landmarks.binarypb` | 19.376 | `bdbcda96dfcb7da883da124aaa2c55dee49770d934f0fcc71747f8c21bdc75b4` |

O bundle de origem não é versionado. Os três modelos `.tflite` acima foram extraídos e versionados com o manifesto, os avisos e a licença Apache 2.0 baseada nos cartões oficiais dos modelos; o texto da licença incluído foi comparado byte a byte, após normalização de quebra de linha, com a publicação oficial Apache. O quarto membro, `geometry_pipeline_metadata_landmarks.binarypb` (19.376 bytes; SHA-256 `bdbcda96dfcb7da883da124aaa2c55dee49770d934f0fcc71747f8c21bdc75b4`), foi validado dentro do bundle, mas não foi extraído nem versionado porque sua proveniência e licença independente ainda não foram estabelecidas. A fonte oficial do grafo confirma que esse metadata só é lido quando se solicita a saída opcional `FACE_GEOMETRY`; não é requisito para landmarks e máscaras 2D. A trilha de efeitos 3D permanece condicionada à proveniência/licença do arquivo. Os modelos não estão em `src/main/assets` nem no APK release. O follow-up desta auditoria registra seu uso temporário em assets e classes exclusivos de debug.

## Assinaturas dos tensores e operadores

Os FlatBuffers foram inspecionados sem executar inferência usando o parser TFLite `2.18.0` e FlatBuffers `25.12.19`. O utilitário reproduzível [inspect_tflite_models.py](../../tools/inspect_tflite_models.py) primeiro valida bytes e SHA-256 contra o manifesto e então imprime tensores e contagens de operadores. As assinaturas observadas foram:

| Modelo | Entrada | Saídas | Operadores |
| --- | --- | --- | --- |
| `face_detector.tflite` | `[1,128,128,3]` `FLOAT32` | `regressors [1,896,16]`; `classificators [1,896,1]` | 164, todos built-in |
| `face_landmarks_detector.tflite` | `[1,256,256,3]` `FLOAT32` | `Identity [1,1,1,1434]`; `Identity_1 [1,1,1,1]`; `Identity_2 [1,1]` | 471, todos built-in |
| `face_blendshapes.tflite` | `[1,146,2]` `FLOAT32` | `StatefulPartitionedCall [52]` | 182, todos built-in |

O vetor de 1.434 valores equivale a 478 triplas de coordenadas produzidas pelo modelo de landmarks; o tensor de 52 valores é a saída de blendshapes. A inspeção da assinatura não determina, sozinha, o significado semântico de todos os tensores nem valida o pré/pós-processamento. O detector requer decodificar 896 caixas e pontuações; o modelo de landmarks requer um recorte/ROI apropriado; o blendshape recebe 146 pontos selecionados. A implementação oficial cria retângulos expandidos e rastreia esses ROIs entre quadros, reexecutando detecção quando perde o rastreamento. A geometria 3D é uma saída opcional e carrega o metadata separado somente quando solicitada ([grafo Face Landmarker](https://github.com/google-ai-edge/mediapipe/blob/master/mediapipe/tasks/cc/vision/face_landmarker/face_landmarker_graph.cc), [grafo do detector e configuração de anchors](https://github.com/google-ai-edge/mediapipe/blob/master/mediapipe/tasks/cc/vision/face_detector/face_detector_graph.cc)). O grafo `face_landmark_cpu.pbtxt` legado usa entrada 192×192 e não deve ser copiado como contrato do modelo atual, cuja entrada inspecionada é 256×256 ([grafo legado](https://github.com/google-ai-edge/mediapipe/blob/master/mediapipe/modules/face_landmark/face_landmark_cpu.pbtxt)). Portanto, esses três arquivos não formam ainda uma API de detecção pronta para plugar no EGL.

## Runtime candidato e atualização

A documentação oficial lista LiteRT Interpreter 1.4.2 como API standalone; para Android moderno, recomenda `CompiledModel`, mas este projeto usa Interpreter 1.4.2 nesta prova isolada porque mantém uma rota offline standalone e permite tentar o GPU delegate sem Play Services. As coordenadas `litert`, `litert-gpu` e `litert-gpu-api`, classes e configuração foram adicionadas apenas ao source set debug. A licença e o escopo estão em `THIRD_PARTY_NOTICES.md`. No NX809J, os três modelos executaram com tensores zero no CPU; `CompatibilityList` recusou o GPU delegate. Isso não atesta operador com dados de imagem, NPU nem comportamento em tempo real. LiteRT 2.x `CompiledModel` segue como candidato separado ([guia oficial Android](https://developers.google.com/edge/litert/android), [guia standalone GPU Interpreter](https://developers.google.com/edge/litert/android/gpu)).

## Limites técnicos

O cartão Face Mesh descreve o caso frontal de selfie; posição, escala, rotação, oclusão, pouca luz e movimento podem degradar a previsão. Logo, um resultado de landmark não equivale a uma máscara segura. O modo protegido precisa bloquear a saída até receber landmarks válidos e recentes, tratar perda/ambiguidade de todos os rostos e cobrir a imagem inteira quando detector, tracker, compositor ou encoder falhar.

O app atual recebe quadros em `SurfaceTexture` e mantém o caminho de vídeo em GPU/EGL. Alimentar um intérprete TFLite normalmente exige um tensor de entrada; copiar cada quadro completo para CPU pode aumentar latência e custo. O protótipo deve primeiro medir a forma de obter um recorte reduzido com timestamp, avaliar delegate disponível no aparelho e quantificar a cópia. Não inferir uso de GPU/NPU apenas pelo modelo do SoC.

## Gates restantes antes de aprovar

1. Confirmar o significado dos tensores, decodificação de anchors/ROI, normalização e pós-processamento contra o grafo oficial. A trilha 2D não depende do metadata geométrico; incluí-lo apenas para efeitos 3D depois de estabelecer sua licença/proveniência.
2. Sonda debug executada no NX809J: CPU e assinaturas passaram para os três modelos, cinco chamadas por modelo; GPU foi reportada incompatível. Ainda faltam aquecimento/estabilidade longa, pico térmico/RAM e comparação com LiteRT 2.x `CompiledModel`, se necessária.
3. Reproduzir preprocessing, anchors, decodificação/NMS, recorte ROI e pós-processamento oficial; validar detecção → landmarks com imagens de validação licenciadas. Os pesos já estão na variante debug, mas não no caminho de vídeo nem no APK release.
4. Integrar processamento assíncrono com prazo máximo e associação ao PTS; manter fail-closed para saída protegida.
5. Medir no NX809J e só então escolher CPU/GPU. A meta de streaming continua sendo avaliada em separado, pois o tempo de inferência não é a latência total.

## Resultado da auditoria inicial

Auditoria documental, hashes, versionamento, inspeção de tensores e inclusão de um runtime de diagnóstico debug concluídos. Naquele estado inicial, a sonda ainda não tinha sido executada; a atualização abaixo registra a medição posterior. Nenhum rosto foi processado e nenhuma tarefa foi marcada. Ainda faltam confirmar pré/pós-processamento, integrar o pipeline à textura EGL com prazos e fail-closed. A licença do metadata 3D também precisa ser resolvida. `FACE-01` permanece aberto, total **10/87**.

## Atualização: runtime de depuração — 2026-12-06

O follow-up [offline_face_models_runtime_probe_2026-12-06.md](offline_face_models_runtime_probe_2026-12-06.md) adiciona LiteRT Interpreter 1.4.2 standalone, GPU delegate e modelos apenas à build debug 0.10.8. O APK foi instalado no NX809J e a sonda sintética executou no CPU: p95 2,78 ms no detector, 3,26 ms em landmarks e 0,14 ms em blendshapes; o delegate GPU foi incompatível. A afirmação histórica de que os pesos ainda não estavam no APK deixa de valer para o APK **debug**; continua valendo para o APK **release**. A inferência facial real segue sem pré/pós-processamento e sem integração ao vídeo; `FACE-01` e todas as tarefas faciais continuam abertas.
