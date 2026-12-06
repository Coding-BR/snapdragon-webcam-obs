# LiteRT local: sonda de runtime facial — 2026-12-06

## Escopo

A versão debug `0.10.8` (`versionCode=36`) ganhou LiteRT Interpreter `1.4.2` standalone, delegate GPU opcional e os três modelos com hashes fixados. Os AARs e pesos são dependências/assets exclusivos de debug; a build release mantém o caminho sem IA e não incorpora esses componentes.

A sonda é acionada explicitamente pelo receiver `.inference.DebugFaceModelProbeReceiver` (permissão Android `DUMP`) ou por `tools/probe_face_models.ps1`. Ela valida SHA-256 e assinatura de entrada de cada modelo, faz uma execução de aquecimento e cinco execuções medidas por rota, usando somente tensores zero. A rota GPU anexa `GpuDelegate`; operadores não cobertos podem continuar na CPU, então sucesso não prova offload integral. A compatibilidade global do aparelho e o resultado por modelo são registrados separadamente. O relatório contém inicialização, p50/p95 de inferência e shapes; fica em `files/diagnostics/face_model_runtime_probe.txt` dentro do armazenamento privado do app. Não abre Activity, câmera, webcam, SRT nem rede; nenhuma imagem ou landmark é coletado.

## Verificação realizada nesta máquina

- `:app:assembleDebug :app:assembleRelease` compilou com sucesso (`BUILD SUCCESSFUL`, 38 s); os avisos foram somente as depreciações preexistentes das cores da barra de sistema.
- O APK debug contém os três `.tflite` e as bibliotecas nativas do LiteRT CPU/GPU: 35.857.012 bytes, SHA-256 `B553689D203D6E8B14FE63322CCD895E38AD53D294C1232189552E31730434C6`.
- O APK release não assinado tem 21.499.792 bytes, SHA-256 `9E99AE753336BEE2F32EDDFD8D136C281818246C7C7B4202DBC37FD31AE5EA31`; a inspeção do ZIP não encontrou modelos nem bibliotecas LiteRT. `dependencyInsight` também encontrou LiteRT em `debugRuntimeClasspath` e nenhum em `releaseRuntimeClasspath`.
- O receiver foi confirmado no manifesto merged debug, com ação explícita e permissão `android.permission.DUMP`; ele não aparece como `DebugFaceModelProbeReceiver` no manifesto release. Após renomear o relatório para `gpu_delegate` para não sugerir offload integral, a build incremental debug também passou em 11 s. O parser PowerShell e `git diff --check` passaram.
- O APK 0.10.8 foi instalado no NX809J sem limpar os dados. A sonda executou três vezes, cada vez com um aquecimento e cinco chamadas medidas, somente com tensores zero. Na execução acionada pelo script corrigido, o SHA-256 e os shapes bateram; os tempos CPU foram:

  | Modelo | Inicialização | Inferência p50/p95 | Threads |
  | --- | ---: | ---: | ---: |
  | Detector 128×128 | 3,97 ms | 2,54/2,78 ms | 4 |
  | Landmarks 256×256 | 9,79 ms | 3,21/3,26 ms | 4 |
  | Blendshapes | 0,78 ms | 0,14/0,14 ms | 4 |

- `CompatibilityList().isDelegateSupportedOnThisDevice` retornou `false`; a rota GPU ficou como `unsupported` para os três modelos. Isso não demonstra disponibilidade de NPU nem descarta outros runtimes/backend.
- A primeira execução do script terminou em timeout apesar de o relatório concluir. O conteúdo lido por `adb` tinha CRLF e o padrão `^status=complete$` não aceitava o `\r`; a expressão agora aceita CRLF. O script também inicia a Activity antes do receiver, remove somente o relatório anterior e, quando `adbd` roda como root, emite o broadcast via UID Android shell (2000), que tem a permissão `DUMP` exigida pelo receiver. A execução subsequente de `tools/probe_face_models.ps1 -TimeoutSeconds 120` retornou código 0 e o relatório completo.
- Tensores zero servem apenas para verificar criação e execução do runtime. Não comprovam faces detectadas, precisão, preprocessamento, ROI, landmarks, throughput ao vivo ou segurança do compositor.
- Nenhuma tarefa do checklist foi marcada; o total continua **10/87** e `FACE-01` permanece aberta.

## Execução manual

Com `0.10.8` debug instalado e ADB autorizado, execute:

```powershell
.\tools\probe_face_models.ps1
```

O relatório será impresso pelo script. Ele inicia o app, remove o relatório anterior, aciona o receiver com a identidade de shell necessária e aguarda o estado completo. Para consultar sem o script, abra o app antes de emitir o broadcast e leia `adb shell run-as com.codingbr.snapdragonweblab cat files/diagnostics/face_model_runtime_probe.txt`. A rodada ocupa CPU por poucos segundos neste aparelho e não é parte do caminho de streaming.

## Próximo gate

O próximo passo é implementar pré-processamento RGB e decodificação BlazeFace conforme o grafo oficial, alimentar o detector com quadros de vídeo do decoder sem bloquear o EGL e sincronizar detecções ao timestamp. Só então medir entrada real/sintética preparada, ROI, landmarks e fila mais recente. O perfil GPU não pode ser selecionado como padrão com a compatibilidade observada; primeiro é preciso avaliar CPU e alternativas documentadas no dispositivo. A proteção de saída continua desligada para inferência até validar rastreamento, expiração e fallback fail-closed.

## Decisão de dependência

A documentação LiteRT lista `1.4.2` como versão mais nova do `Interpreter`, e a rota standalone documenta os artefatos `litert`, `litert-gpu`, `litert-gpu-api` e as classes `CompatibilityList`/`GpuDelegate`. A opção 2.x `CompiledModel` continua possível para migração posterior, mas não foi incluída nesta fase. As referências ao vivo e as opções de GPU estão na [guia Android LiteRT](https://developers.google.com/edge/litert/android) e [guia standalone GPU Interpreter](https://developers.google.com/edge/litert/android/gpu).
