# Plano de implementação e validação V3

Aplicativo Android para usar a EMEET S600L no REDMAGIC 11 Pro (NX809J), melhorar a imagem no telefone e enviar o resultado ao OBS pela rede local. A câmera interna é a fonte de desenvolvimento enquanto a S600L não estiver disponível. As referências de página abaixo são de `projeto_snapdragon_webcam_obs_v3.pdf`.

## Como acompanhar

- `[ ]` significa pendente. `[x]` significa que o critério daquela tarefa foi atendido com evidência. Os IDs permanecem os mesmos em commits, relatórios e discussões.
- Cada tarefa contém a implementação ou verificação esperada. Quando uma tarefa exigir hardware ou uma medição, registre o resultado observado antes de marcá-la. Se já houver código e faltar validação, deixe a caixa aberta e anote o que avançou.
- Registre a evidência em [TEST_RESULTS.md](TEST_RESULTS.md) ou em um relatório vinculado a ele. Use o ID da tarefa, commit ou versão do APK, ambiente, método, resultado e referência ao log ou artefato. Registre falhas e condições de reteste no mesmo lugar.
- Ao concluir um lote, atualize as caixas e os registros correspondentes, faça o commit e publique no GitHub. Artefatos públicos devem omitir números de série, credenciais, rostos e outros dados pessoais.

## Ordem de trabalho

| Marco | O que comprova | Dependência |
| --- | --- | --- |
| Telefone → OBS | Captura interna, processamento compartilhado e transmissão H.264 com áudio na LAN. | NX809J e PC com OBS. |
| Efeitos faciais 2D | Máscara, recortes e proteção em prévia 1080p30 com a câmera interna. A aceitação com a S600L é repetida depois. | Pipeline comum, compositor e teste com material de referência. |
| MVP EMEET 1080p30 | S600L capturando, com controles, processamento sem IA e saída estável no OBS. | S600L, suporte USB validado e medição de 30 min. |
| V3 integrada | Controles automáticos, perfis, fundo virtual, efeitos faciais e entrega documentada. | MVP, integração e verificações de regressão. |
| Metas avançadas | 1080p60, 4K30 nativo, upscale, NPU e efeitos 3D avaliados conforme o perfil. | Medições próprias e hardware correspondente. |

Começar por **BASE-04** e **PIPE-01**, seguidos de **PIPE-02** e **GPU-01** para ligar a captura e o compositor. A partir daí, desenvolver a saída OBS, os filtros e os efeitos 2D com a câmera interna. Em paralelo, avançar em **BASE-05/06** e **USB-01/02**. A partir de **USB-03**, a aceitação de USB depende da S600L. Os resultados de 1080p60, 4K30 e upscale são registrados por perfil.

O app deve processar dados localmente, manter o caminho sem IA e usar modelos pré-treinados. Preservar o firmware original da webcam. Nas interfaces USB, trabalhar com leitura de descritores e controles documentados dentro das faixas informadas.

## 1. Base e auditoria · PDF pp. 8, 10

- [x] **BASE-01** Versionar o protótipo Kotlin com Gradle Wrapper e instruções de compilação e instalação. Evidência no commit `f3d1fc2` e no [README](../README.md).
- [x] **BASE-02** Compilar o APK debug e instalar no NX809J com Android 16. Evidência em [TEST_RESULTS.md](TEST_RESULTS.md).
- [x] **BASE-03** Confirmar prévia interna e diagnóstico de quadros. Evidência de prévia 1280×720, análise YUV 640×360, 14,3 FPS e p95 de 70 ms entre quadros analisados em observação curta. [TEST_RESULTS.md](TEST_RESULTS.md)
- [ ] **BASE-04** Verificar o APK corrigido no aparelho. Confirmar câmera frontal e traseira, proporção, espelhamento, rotação, barras do sistema, pausa e retomada. Registrar o resultado por orientação.
- [ ] **BASE-05** Fixar um commit do KrinikCam original, auditar dependências e licença, compilar isoladamente e medir o que funcionar com a câmera interna. Registrar se vale reaproveitar código ou manter o app Kotlin atual como base. Reabrir a parte USB da comparação com a webcam em mãos.
- [ ] **BASE-06** Comparar os candidatos da especificação para UVC, MJPEG e transporte, incluindo DroidUVC, AndroidUSBCamera, libuvc, libjpeg-turbo e RootEncoder onde aplicável. Registrar a escolha, versão ou commit, licença, caminhos nativos ARM64 e limitações antes de incorporar código.

## 2. Pipeline comum · PDF pp. 4, 5, 8, 9

- [ ] **PIPE-01** Fazer `FrameSource` entregar quadros ou texturas ao pipeline. Definir formato, dimensão, metadados de cor, orientação, recorte, espelhamento, timestamp monotônico, origem e responsabilidade por liberar buffers. Comprovar que o consumidor recebe a mesma interface com Camera2 e com uma fonte sintética.
- [ ] **PIPE-02** Ligar os contratos `FrameProcessor`, `MaskProvider` e `StreamSink` a um fluxo executável. Usar filas de 2–3 quadros, descartar atrasados, registrar perdas por etapa e demonstrar memória limitada sob carga.
- [ ] **PIPE-03** Serializar abertura, configuração e encerramento da câmera, invalidando callbacks de sessões antigas. Validar permissão recusada, alternância de lente, saída e retorno do app e câmera ocupada.
- [ ] **PIPE-04** Medir no NX809J os modos Camera2 suportados e a cadência real de captura, análise e saída em separado. Tentar 1080p30 e registrar o modo obtido. Selecionar uma alternativa de resolução ou FPS quando o modo solicitado falhar.
- [ ] **PIPE-05** Implementar diagnóstico exportável por sessão. Incluir contagem de quadros, lacunas de timestamp, descarte por estágio, FPS, p50/p95/p99 por etapa, resolução, bitrate, RAM, temperatura/estado térmico, energia e uso de CPU/GPU, com backend de IA quando presente. Identificar métricas indisponíveis. Usar Perfetto, Thermal API e logs MediaCodec conforme aplicável.
- [ ] **PIPE-06** Preparar uma cena ou fonte sintética reproduzível para validar cor, orientação, falhas e latência sem a S600L. Registrar comandos, configuração e versão dos materiais de teste.

## 3. Codificação, áudio e OBS · PDF pp. 5, 8, 9

- [ ] **OBS-01** Enviar a saída do compositor a uma Surface do MediaCodec com H.264 por hardware. Confirmar o codec escolhido, monotonicidade de PTS, configuração de bitrate e keyframes de 1–2 s. Preferir desativar B-frames quando suportado e avaliar H.265 separadamente se necessário.
- [ ] **OBS-02** Implementar pelo menos um transporte de referência, SRT com papéis caller/listener documentados ou RTMP via servidor local. Demonstrar vídeo da câmera interna no OBS e registrar parâmetros e instruções de reprodução na LAN.
- [ ] **OBS-03** Capturar áudio do telefone com permissão própria, fornecer a faixa ao transporte e alinhar relógios de áudio e vídeo. Validar a seleção de fonte e medir o desvio A/V no OBS. A fonte UAC será verificada em USB-08.
- [ ] **OBS-04** Validar início, parada, queda e restauração da rede, reinício do receptor e mudança de perfil. Confirmar filas limitadas durante interrupções e retomada sem congelar a interface. Documentar configuração de acesso local, firewall e autenticação quando disponíveis.
- [ ] **OBS-05** Fazer um ensaio do telefone ao OBS em 1080p30 ou registrar o modo atingido e seu gargalo. Medir FPS, perdas, desvio A/V e latência ponta a ponta conforme o protocolo abaixo.

## 4. Processamento de imagem na GPU · PDF pp. 4–7, 9

- [ ] **GPU-01** Implementar o compositor OpenGL ES/EGL sobre texturas e o perfil Original com bypass. Validar cor, faixa, proporção e orientação com carta de cores e cena de referência. Preferir superfícies e texturas compartilhadas e medir cópias antes de considerar AHardwareBuffer ou Vulkan.
- [ ] **GPU-02** Adicionar conversão de cor, curva de tons, contraste, LUT e nitidez moderada. Permitir comparação A/B com a fonte original e aplicar a mesma composição à prévia e ao encoder.
- [ ] **GPU-03** Adicionar redução conservadora de ruído espacial e temporal e tratamento de blocos MJPEG e cintilação. Rejeitar histórico em movimento, medir artefatos contra o bypass e repetir o teste de blocos com MJPEG real em USB-06.
- [ ] **GPU-04** Adicionar medição de histograma, saturação de realces, ruído em regiões estáticas, movimento e nitidez, com região facial quando disponível. Validar sinais em cenas conhecidas e entregar os valores ao ajuste automático.
- [ ] **GPU-05** Implementar a degradação térmica observável. Desativar upscale caro, reduzir frequência de máscara e denoise, depois reduzir FPS ou resolução. Aceitar apenas com perfil e logs mostrando a transição e com a proteção térmica do Android preservada.

## 5. Efeitos faciais 2D · PDF pp. 11–14

- [ ] **FACE-01** Integrar MediaPipe Face Landmarker em `LIVE_STREAM` sobre imagem reduzida. Fixar versões e hash dos pesos e validar timestamps, recorte, rotação, escala e espelhamento dos landmarks.
- [ ] **FACE-02** Importar PNG/WebP local com validação de tamanho e transparência. Ancorar máscara 2D à cabeça e oferecer prévia com escala, rotação, deslocamento, cor e opacidade. Demonstrar troca de efeito durante saída ativa.
- [ ] **FACE-03** Implementar recortes pelos contornos reais das pálpebras e lábios. Permitir olhos e boca independentes, ajuste de margens, suavização e estabilidade. Testar fala e piscadas.
- [ ] **FACE-04** Fazer a saída protegida depender do compositor. Quando o rastreamento falhar, expirar, sair do quadro ou ficar abaixo da confiança, exibir tela neutra ou fallback totalmente opaco. Começar com 0,7 de confiança e 100 ms de idade máxima, com retorno dos recortes somente após estabilidade. Validar troca de fonte, efeito e perfil com a proteção ativa.
- [ ] **FACE-05** Tratar múltiplos rostos cobrindo todos ou bloqueando a saída até selecionar o alvo. Verificar a cobertura dos outros rostos após a seleção. Salvar presets versionados com asset, transformações, recortes, margens, suavização, proteção, fundo e qualidade. Manter quadros e landmarks no dispositivo e explicar na interface os limites da proteção visual.
- [ ] **FACE-06** Validar a prévia 2D em 1080p30 primeiro no telefone com fala, piscadas, óculos, barba, baixa luz, rotação, aproximação, oclusão e múltiplos rostos. Anotar atraso, tremor e desalinhamento. Com a saída OBS disponível, inspecionar quadro a quadro durante falhas e exigir zero quadros crus e zero vazamentos das regiões bloqueadas.
- [ ] **FACE-07** Repetir o ensaio de proteção e alinhamento com a S600L, incluindo desconexão USB. Medir durante 30–60 min com efeitos ativos, compilando desempenho e segurança visual. Manter o caso aberto se algum quadro cru passar durante a falha.

## 6. Aquisição da EMEET S600L · PDF pp. 2–4, 8, 10

- [ ] **USB-01** Preparar seleção por USB Host, permissão explícita, enumeração, tratamento de eventos e testes com descritores sintéticos. Abrir por `UsbManager` e `UsbDeviceConnection`, sem root ou acesso direto a `/dev/video*` e `/dev/hidraw`.
- [ ] **USB-02** Adaptar o backend UVC ao contrato do pipeline e definir propriedade exclusiva da sessão USB. Validar liberação de interfaces, recursos e buffers com fixtures antes do teste físico.
- [ ] **USB-03** Inventariar a S600L real em leitura. Exportar VID/PID, revisão, velocidade negociada, interfaces UVC/HID/UAC, endpoints, terminais, unidades, modos e controles. Registrar firmware apenas se exposto por acesso documentado e mascarar o serial.
- [ ] **USB-04** Verificar OTG, energia e dados simultâneos com hub alimentado, além de Ethernet quando disponível. Registrar cabo, hub e topologia e demonstrar remoção e reconexão sem travar o app.
- [ ] **USB-05** Validar negociação real de 1080p30 em MJPEG e registrar modos 1080p60 MJPEG, 4K30 e YUY2 quando anunciados e viáveis. Conferir modo negociado, cadência, tamanho dos quadros e perdas. Registrar modos indisponíveis.
- [ ] **USB-06** Decodificar MJPEG e encaminhar quadros ao compositor com os timestamps originais. Validar cor, faixa e subamostragem. Com gravação local autorizada, comparar amostras MJPEG originais com as decodificadas e evitar recompressões intermediárias.
- [ ] **USB-07** Validar perda de sinal, retirada de cabo, retomada, câmera usada por outro app e transição manual entre Camera2 e UVC. Confirmar que sessões antigas liberem os recursos e que a proteção permaneça efetiva na transição.
- [ ] **USB-08** Verificar a entrada UAC da webcam, se anunciada, e o fallback para microfone do telefone. Medir sincronismo no OBS nas combinações suportadas de captura, áudio e alimentação.

## 7. Controles físicos e perfis · PDF pp. 3, 6, 8

- [ ] **CTRL-01** Implementar `CameraControlBackend` com leituras UVC de suporte e de faixa, conforme disponíveis. Exibir somente controles suportados e usar unidades, limites, passos e defaults reportados pela câmera. Exportar a matriz de controles confirmados.
- [ ] **CTRL-02** Implementar escrita para a lista de controles autorizados pela especificação, incluindo exposição, ganho, foco, zoom, brilho, contraste, saturação, matiz, gamma, nitidez, balanço de branco, anticintilação e contraluz. Serializar no worker USB, respeitar limites e timeout, confirmar com leitura e verificar a restauração de estados iniciais.
- [ ] **CTRL-03** Adaptar ao Android apenas os relatórios conhecidos de iluminação do `emeetctl`. Verificar VID/PID, interface, ID, tamanho e revisão do relatório. Demonstrar que falha ou falta de HID deixa o vídeo ativo. Preservar o firmware e manter alterações restritas aos controles documentados.
- [ ] **CTRL-04** Implementar Original, Natural, Pouca luz, Estúdio e Manual. Permitir restaurar valores, congelar ajustes e visualizar mudanças. Testar que perfis com a mesma intenção funcionam nas fontes disponíveis e lidam com controles ausentes.
- [ ] **CTRL-05** Implementar ajuste automático opcional. Usar métricas de GPU-04, histerese, ajustes lentos iniciais de 0,5–2 s, tempo para estabilizar e limite de exposição compatível com o FPS. Na falha de leitura, interromper o ajuste, avisar e manter a transmissão. Comparar com a origem em pouca luz, movimento e iluminação com cintilação.

## 8. Segmentação, modo sem IA e recursos avançados · PDF pp. 5, 7–9, 11–14

- [ ] **IA-01** Implementar modo sem IA com captura, controles, filtros convencionais e OBS funcionais mesmo sem modelo ou acelerador disponíveis. Usar upscale convencional para a comparação de referência e testar a troca de modo.
- [ ] **IA-02** Integrar segmentação pré-treinada local em resolução reduzida, com refinamento temporal e de bordas na GPU. Implementar remover, desfocar e substituir fundo. Comparar cabelo, movimento e pouca luz com a referência.
- [ ] **IA-03** Auditar os pesos, sua licença e hash, conversão e redistribuição de runtimes antes de empacotar. Comparar CPU/GPU com Qualcomm QNN/QAIRT quando disponível. Confirmar execução real no backend selecionado e comparar latência, qualidade de landmarks e custo de cópia.
- [ ] **IA-04** Avaliar restauração temporal e upscale leve convencional e por IA, com movimento, textura e temperatura. Comparar 1080p60 original, 1080p60 melhorado, 4K30 nativo e 1080p ampliado. Entregar o parecer e deixar o recurso experimental desligado por padrão.
- [ ] **IA-05** Implementar importação validada de GLB/glTF e render de objeto 3D e avatar completo se a etapa avançada for adotada. Verificar pose, materiais, iluminação, oclusão, fallback opaco e, quando disponível, expressões por blendshapes. Testar junto de fundo e upscale conforme o orçamento térmico.

## 9. Aceitação e entrega · PDF pp. 9, 10, 14

- [ ] **ENT-01** Registrar baseline da S600L no PC e no Android em bypass, com a mesma cena, distância e iluminação e com resolução e bitrate equivalentes onde possível. Repetir com controles, GPU e GPU + IA. Medir clipping, ruído, nitidez, cor quando calibrada, cintilação e ghosting.
- [ ] **ENT-02** Validar S600L → Android → OBS em 1080p30 por 30 min, com ≥29,7 FPS sustentados, perdas ≤1%, p95 ponta a ponta ≤250 ms e desvio A/V ≤50 ms. Registrar modo, configurações e resultados do ensaio.
- [ ] **ENT-03** Validar a V3 integrada com filtros, perfis, segmentação e efeitos 2D, incluindo proteção, rotação e reconexão USB/rede. Repetir as medições de imagem, estabilidade e A/V com os efeitos ativos e vincular a evidência de FACE-07.
- [ ] **ENT-04** Avaliar a meta 1080p60 por 60 min com filtros e segmentação, ≥59,4 FPS, perdas ≤1%, p95 ponta a ponta ≤150 ms em LAN cabeada e desvio A/V ≤50 ms. Medir 4K30 nativo separadamente se negociado. Registrar resultados alcançados e limitações por perfil.
- [ ] **ENT-05** Entregar APK debug compatível com ARM64, hash, código versionado e instruções de build, instalação e OBS. Juntar inventário USB, controles suportados, presets, logs, resultados dos ensaios, vídeo A/B com imagem autorizada e relatório de licenças e limitações. Antes de marcar qualquer marco como entregue, conferir todos os critérios correspondentes.

## Protocolo de medição

- Execute as variantes na mesma cena e registre iluminação, distância, fonte, modo negociado, tempo de execução, codec, bitrate, transporte, aparelho, versão de Android e versão do OBS. Compare saídas com o mesmo modo e bitrate quando possível.
- Registre quadros na aquisição, no processamento, na codificação e na chegada ao OBS. Declare a janela e o denominador usados para calcular as perdas. Registre FPS, percentis de intervalos e tempos por estágio separadamente.
- Para latência ponta a ponta, capture um marcador visual com tempo conhecido na cena e compare a ocorrência na saída OBS. Use um evento simultâneo de áudio e vídeo para medir o desvio A/V no início e no fim. Separe o intervalo entre frames da latência ponta a ponta.
- Para proteção facial, grave localmente a saída OBS com material autorizado, provoque falhas planejadas e inspecione a sequência quadro a quadro. Registre o intervalo avaliado, quantos quadros foram examinados e quaisquer regiões expostas.
- Identifique cenário, versão, ferramentas e condições térmicas no relatório. Para tarefas objetivas, um resultado abaixo da meta fica registrado como pendente. Para tarefas de avaliação experimental, o relatório pode documentar tanto adoção quanto descarte.

## Modelo de registro

| ID | Commit/APK e ambiente | Método e duração | Resultado versus critério | Evidência e pendências |
| --- | --- | --- | --- | --- |
| ID da tarefa | Versão e equipamentos | Passos para reproduzir | Valores observados e decisão | Link para log, relatório ou artefato |

## Referências Android

- [Prévia Camera2 e orientação](https://developer.android.com/media/camera/camera2/camera-preview)
- [Suporte a superfícies redimensionáveis](https://developer.android.com/codelabs/android-camera2-preview)
- [Tratamento das barras do sistema](https://developer.android.com/codelabs/edge-to-edge)
