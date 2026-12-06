# LiteRT local: sonda de runtime facial — 2026-12-06

## Escopo

A versão debug `0.10.8` (`versionCode=36`) ganhou LiteRT Interpreter `1.4.2` standalone, delegate GPU opcional e os três modelos com hashes fixados. Os AARs e pesos são dependências/assets exclusivos de debug; a build release mantém o caminho sem IA e não incorpora esses componentes.

A sonda é acionada explicitamente pelo receiver `.inference.DebugFaceModelProbeReceiver` (permissão Android `DUMP`) ou por `tools/probe_face_models.ps1`. Ela valida SHA-256 e assinatura de entrada de cada modelo, faz uma execução de aquecimento e cinco execuções medidas por rota, usando somente tensores zero. A rota GPU anexa `GpuDelegate`; operadores não cobertos podem continuar na CPU, então sucesso não prova offload integral. A compatibilidade global do aparelho e o resultado por modelo são registrados separadamente. O relatório contém inicialização, p50/p95 de inferência e shapes; fica em `files/diagnostics/face_model_runtime_probe.txt` dentro do armazenamento privado do app. Não abre Activity, câmera, webcam, SRT nem rede; nenhuma imagem ou landmark é coletado.

## Verificação realizada nesta máquina

- `:app:assembleDebug :app:assembleRelease` compilou com sucesso (`BUILD SUCCESSFUL`, 38 s); os avisos foram somente as depreciações preexistentes das cores da barra de sistema.
- O APK debug contém os três `.tflite` e as bibliotecas nativas do LiteRT CPU/GPU: 35.857.012 bytes, SHA-256 `B553689D203D6E8B14FE63322CCD895E38AD53D294C1232189552E31730434C6`.
- O APK release não assinado tem 21.499.792 bytes, SHA-256 `9E99AE753336BEE2F32EDDFD8D136C281818246C7C7B4202DBC37FD31AE5EA31`; a inspeção do ZIP não encontrou modelos nem bibliotecas LiteRT. `dependencyInsight` também encontrou LiteRT em `debugRuntimeClasspath` e nenhum em `releaseRuntimeClasspath`.
- O receiver foi confirmado no manifesto merged debug, com ação explícita e permissão `android.permission.DUMP`; ele não aparece como `DebugFaceModelProbeReceiver` no manifesto release. Após renomear o relatório para `gpu_delegate` para não sugerir offload integral, a build incremental debug também passou em 11 s. O parser PowerShell e `git diff --check` passaram.
- A sonda **não foi executada no NX809J** e a versão `0.10.8` **não foi instalada**. Portanto não há resultado de CPU/GPU, compatibilidade de operadores no aparelho, latência ou uso térmico/RAM.
- Tensores zero servem apenas para verificar criação e execução do runtime. Não comprovam faces detectadas, precisão, preprocessamento, ROI, landmarks, throughput ao vivo ou segurança do compositor.
- Nenhuma tarefa do checklist foi marcada; o total continua **10/87** e `FACE-01` permanece aberta.

## Execução manual quando o telefone estiver disponível

Com `0.10.8` debug instalado e ADB autorizado, execute:

```powershell
.\tools\probe_face_models.ps1
```

O relatório será impresso pelo script. Para consultar sem o script, o receiver pode ser iniciado via broadcast explícito e o resultado lido com `adb shell run-as com.codingbr.snapdragonweblab cat files/diagnostics/face_model_runtime_probe.txt`. A rodada pode ocupar CPU/GPU por dezenas de segundos; não é parte do caminho de streaming.

## Decisão de dependência

A documentação LiteRT lista `1.4.2` como versão mais nova do `Interpreter`, e a rota standalone documenta os artefatos `litert`, `litert-gpu`, `litert-gpu-api` e as classes `CompatibilityList`/`GpuDelegate`. A opção 2.x `CompiledModel` continua possível para migração posterior, mas não foi incluída nesta fase. As referências ao vivo e as opções de GPU estão na [guia Android LiteRT](https://developers.google.com/edge/litert/android) e [guia standalone GPU Interpreter](https://developers.google.com/edge/litert/android/gpu).
