# Arquitetura do produto

## Fluxo confirmado

```mermaid
flowchart LR
  CAM[EMEET S600L] -->|USB UVC + UAC; HID de luz se confirmado| PC[Agente Windows]
  PC -->|vídeo/áudio pela rede local| PHONE[REDMAGIC: decoder + processamento]
  PHONE -->|vídeo processado e áudio sincronizado| OBS[PC: OBS Studio]
```

A webcam externa conecta somente ao PC. O agente Windows enumera e captura a câmera, controla UVC/HID quando disponível e captura áudio UAC. O telefone recebe o fluxo pela rede local, faz o processamento e envia a saída de volta para o PC/OBS. O app Android não abre Camera2 e não enumera a webcam por USB. O modo sem IA deve funcionar.

## Decisões e itens ainda abertos

| Decisão | Estado | Nota |
| --- | --- | --- |
| Onde a webcam conecta | Confirmado | USB do PC, nunca do telefone. |
| Onde ocorre o processamento | Confirmado | REDMAGIC recebe dados do PC e processa localmente. |
| Privacidade | Confirmado | Fluxo local; sem upload para nuvem como requisito de execução. |
| Transporte de mídia | SRT atual, medido no 0.10.3 | O vídeo PC↔Android usa SRT pela LAN; a webcam usa USB somente até o PC. Em 720p30/30 ms por perna, dois round-trips físicos no 0.10.3 deram p50/p95 306,8/424,2 e 310,3/625,2 ms; um ensaio sintético de 30 s deu 310,5/329,6 ms. A meta p95 de 250 ms ainda falha; ver [evidência SRT](evidence/srt_latency_jitter_nx809j_0.10.3_2026-12-06.md). |
| LocalSend | Referência somente para descoberta | O protocolo define descoberta UDP multicast e transferência de arquivos por REST HTTP(S). O projeto usa beacon multicast próprio para pareamento PC↔Android; desde 0.10.5, o receptor seleciona explicitamente a interface da rede ativa. A validação dinâmica dessa correção ainda está pendente. O transporte contínuo de quadros permanece SRT; a API de arquivo LocalSend não é usada para vídeo. |
| Captura no Windows | CLI candidato implementado | `tools/pc_agent.ps1` usa FFmpeg/DirectShow, calcula IDs locais a partir do moniker e oculta o identificador bruto ao listar fontes. A S600L foi capturada por USB no PC em MJPEG 1280×720@30. Há seleção opcional `-VideoEncoder h264_amf`; o padrão `auto` continua preferindo x264 até comparar o caminho PC→NX809J→OBS. A escolha final da API aguarda M1. |
| Entrada de vídeo no Android | SRT padrão; RTSP/H.264 experimental no 0.10.4 | O PC abre listener SRT e o telefone conecta como caller (`srtdroid 1.10.1`). A topologia inversa mantinha um `accept()` nativo ativo e causava conflito de porta; o app usa PC listener/telefone caller. O `ProgressiveMediaSource` do Media3 1.11.1 reporta `live=true`, mas sua timeline é fixa (`isDynamic=false`), sem janela móvel ou live offset; o código upstream fixa esse campo em `false`, então `LiveConfiguration` não cria catch-up ([auditoria da timeline](evidence/media3_progressive_live_edge_audit_2026-12-06.md)). O round-trip S600L 0.9.7 chegou ao OBS em 720p30, p95 328 ms e primeira imagem em 6,6 s. No teste físico 0.10.4, 913 quadros pareados deram p50/p95 295,6/445,3 ms, primeira imagem em 7,9 s; a meta permanece aberta. Duas medições sintéticas RTSP/RTP-TCP tiveram p95 368,9/371,3 ms e buffer de player 630/643 ms, piores que as duas execuções SRT estáveis (324,5/330,9 ms); SRT permanece padrão. O teste RTSP requer normalização de uma linha SDP do MediaMTX no harness; veja [evidência](evidence/rtsp_media3_input_comparison_0.10.4_2026-12-06.md). A ponte MediaMTX/WHEP passou somente em loopback PC→browser; o teste Android/Wi‑Fi continua pendente ([estudo](evidence/webrtc_transport_spike_2026-12-06.md)). |
| Saída Android → PC/OBS | SRT/MPEG-TS físico demonstrado no 0.9.7 | StreamPack `3.2.1` recebe a superfície EGL de identidade e publica vídeo SRT como caller. O round-trip físico da S600L chegou ao OBS a ~30 FPS no 0.9.7. A interface do app não foi inspecionada; o fluxo físico mediu p50/p95 297/328 ms. Áudio e recuperação após perda real de rede ainda faltam. |
| Áudio | Endpoint Windows enumerado; rota em avaliação | DirectShow lista `Microfone (EMEET SmartCam S600L)` e seus formatos PCM. Nenhum áudio foi capturado. Ainda é preciso escolher áudio no PC/OBS com compensação ou transporte pelo telefone e medir sincronismo. |
| Interface Windows | CLI PowerShell inicial | `doctor`, `devices`, `formats`, `synthetic` e `camera`; executa localmente, mostra o estado no terminal e não muda o Firewall. Uma UI gráfica continua fora do MVP inicial até o fluxo M1 ser comprovado. |

### Wi‑Fi, SRT e LocalSend

O cabo USB conecta a EMEET ao PC; não transporta o vídeo do PC ao telefone. A entrada PC → Android e o retorno Android → PC usam Wi‑Fi/SRT. Os novos ensaios foram feitos em 5 GHz, canal 149, com RSSI reportado de −26 dBm e link rate negociado de 866 Mb/s; link rate não é throughput medido. O ensaio sintético de 30 s ficou em p50/p95 310,5/329,6 ms. Nos dois ensaios físicos da S600L, o p95 variou de 424,2 a 625,2 ms. No segundo, o pico tardio coincidiu aproximadamente com RTT SRT mais alto (entrada/saída p95 em janelas curtas ~38/29 ms), filas de socket até 226/67 ms e buffer do player até 463 ms; não houve perdas/retransmissões. A tendência aponta para rajadas de fila no enlace e no player, mas ainda não prova causalidade. A [evidência](evidence/srt_latency_jitter_nx809j_0.10.3_2026-12-06.md) mantém separados idade ponta a ponta, RTT SRT e variação de RTT.

O [protocolo LocalSend](https://github.com/localsend/protocol/blob/main/README.md) define anúncios de descoberta via UDP multicast e sessões de transferência de arquivos por HTTP(S). Para o projeto, a descoberta é uma etapa de controle separada: o agente PC envia um beacon próprio, limitado à LAN, em `239.255.42.99:39710` uma vez por segundo enquanto opera como listener. O NX809J valida o esquema e o IPv4 privado, remove agentes que não anunciam por 5 s e preenche o endpoint SRT; não inicia a conexão automaticamente. O agente envia porta, latência e modo solicitado, sem hostname, serial ou credenciais. `-DisableDiscovery` mantém disponível o fluxo de endereço manual. A API de transferência de arquivos do LocalSend não é usada para mídia; o vídeo contínuo permanece SRT, cujas filas e timestamps são medidos no caminho.

A descoberta usa multicast IPv4 e requer que PC e NX809J estejam na mesma LAN, com multicast permitido pelo ponto de acesso; isolamento entre clientes, VPN ou políticas de rede podem impedir a detecção. Nesse caso, o endpoint pode ser informado manualmente e o agente não altera o Firewall. O app mantém a recepção multicast somente enquanto a Activity está visível e libera o `MulticastLock` ao sair do primeiro plano. Ele mira `targetSdk 35`; antes de atualizar para target 37, será necessário tratar `ACCESS_LOCAL_NETWORK` em runtime conforme a [política Android de rede local](https://developer.android.com/privacy-and-security/local-network-permission). A descoberta reduz digitação e não mede nem altera latência/jitter de vídeo.

Durante uma sessão, a Activity aplica `FLAG_KEEP_SCREEN_ON` enquanto a entrada ou o retorno estiver solicitado e limpa a flag ao parar ou esgotar as tentativas. Isso evita que o timeout normal da tela interrompa uma sessão mantida visível. Conforme a [documentação Android](https://developer.android.com/develop/background-work/background-tasks/awake/screen-on), a flag só vale enquanto a janela está visível; ao ir para segundo plano, a tela pode apagar. O app ainda não implementa serviço de foreground para manter mídia ativa com a tela apagada ou Activity em segundo plano.

`SPIKE-02` ainda compara WebRTC com a entrada SRT. O SDK Android candidato tem um `TextureBuffer` OpenGL que pode se integrar à composição EGL, mas depende de um emissor e sinalização SDP/ICE no PC, inexistentes no agente atual, e não foi medido no NX809J. A entrada RTSP/H.264 também foi adicionada como experimento no 0.10.4: duas medições sintéticas não reduziram p95 nem buffer em relação às execuções SRT estáveis. Ela permanece opcional, não substitui SRT e não fecha `SPIKE-02` nem a meta de latência. O teste RTSP usa um proxy de SDP do harness, sem alterar os quadros; evidência em [rtsp_media3_input_comparison_0.10.4_2026-12-06.md](evidence/rtsp_media3_input_comparison_0.10.4_2026-12-06.md). O estudo WebRTC e as fontes estão em [webrtc_transport_spike_2026-12-06.md](evidence/webrtc_transport_spike_2026-12-06.md).

O app amostra estatísticas nativas dos sockets SRT de entrada e saída uma vez por segundo: taxa, banda estimada, RTT, perdas, retransmissões, descartes, fila e atraso TSBPD. Ao conectar a entrada, registra também a latência de recepção efetiva reportada pelo socket após a negociação, separada do valor solicitado pela URL. O harness Windows grava `tsbpd_delay_ms` e a fila em `srt_link_samples.csv`; o CSV de correlação PC↔Android inclui colunas para latência solicitada/negociada, TSBPD, fila SRT e buffer do player. Os resumos apresentam p50/p95 de RTT, fila e TSBPD, além da taxa e dos deltas dos contadores. A variação EWMA calcula diferenças entre amostras de RTT suavizado; não é jitter de pacotes nem latência ponta a ponta. Em 0.10.3, o teste físico de maior atraso teve zero perdas/retransmissões, mas rajadas de RTT/fila e buffer do player até 463 ms. O sintético de 30 s foi mais estável; os próximos ensaios usarão correlação temporal calibrada antes de atribuir os picos a um componente. A URL atual pede 30 ms; confirmar o valor negociado e compará-lo com fila SRT e buffer do player durante uma sessão continua pendente. Método e limites estão em [evidência da latência negociada](evidence/srt_negotiated_latency_2026-12-06.md).

Os medidores Windows sintético e físico também calculam a variação interquadros como `abs(age[n] - age[n-1])`, com p50/p95 e EWMA de fator 1/16, usando o mesmo relógio monotônico do PC para origem e retorno. Ela inclui o pipeline inteiro — no ensaio físico, desde após DirectShow — e indica irregularidade na idade dos quadros; não isola jitter da rede.

Para alinhar os diagnósticos do telefone com essa série, cada harness abre um shell ADB persistente e amostra `date +%s%3N` sete vezes no início e no fim. Seleciona a amostra com menor RTT, mapeia o epoch do Android para QPC do PC entre os dois pontos e registra a incerteza conservadora, incluindo metade do RTT e a resolução de 1 ms. O CSV `android_pc_clock_correlation.csv` relaciona `player_buffered_duration_ms`, estatísticas SRT e `frame_timing` às idades dos quadros numa janela de ±1 s. Um desvio aparente acima de 1% invalida o mapeamento. A sonda de calibração isolada no NX809J encontrou RTT mínimo de 28,84 ms (limite estimado de ±15,42 ms); isso não é uma medição de vídeo. A confirmação com o fluxo ativo ainda depende do próximo ensaio com o telefone desbloqueado. Consulte [a evidência da calibração e do método](evidence/android_pc_clock_correlation_2026-12-06.md).

### Rede local, portas e firewall (configuração candidata)

| Fluxo | Listener | Caller | Porta padrão |
| --- | --- | --- | ---: |
| PC → REDMAGIC | PC: agente de captura em SRT listener | Android: SRT caller para o IP privado do PC | UDP 9998 |
| REDMAGIC → PC/OBS | PC/OBS: Media Source em SRT listener | Android: SRT caller para o IP privado do PC | UDP 9999 |

As portas 9998 e 9999 são valores de configuração sugeridos, não serviços públicos fixos; ambos os lados precisam usar a mesma porta e URL SRT de acordo com a direção. Os harnesses de teste usam UDP 39712 (entrada) e 39713 (retorno) por padrão para separar os testes de uma sessão de uso. A URL atual usa `latency=30000`, isto é, 30 ms no parâmetro SRT, que é expresso em microssegundos.

O aplicativo Android declara `INTERNET`. Os scripts não criam nem alteram regras do Firewall. Se o perfil de rede do Windows bloquear o tráfego, o operador deve permitir manualmente o executável/processo e a porta UDP escolhidos apenas na rede privada local; não encaminhar essas portas no roteador nem expor o listener à Internet. A configuração automática e o teste de negação do Firewall continuam pendentes.

### IA local e telemetria

MediaPipe Tasks e ML Kit foram rejeitados para o modo estritamente local: seus termos descrevem envio de métricas de desempenho/uso e contatos ocasionais a servidores. O bundle oficial Face Landmarker float16/1 foi validado; três modelos TFLite com procedência e hashes fixados estão versionados em `models/face_landmarker_float16_1`, com avisos e licença. O metadata geométrico foi validado no bundle, mas omitido até comprovar sua licença independente. A build debug 0.10.8 inclui LiteRT Interpreter 1.4.2 standalone, delegate GPU opcional e os pesos para uma sonda sintética; no NX809J, tensores zero executaram pelo CPU em 4 threads, e `CompatibilityList` marcou o delegate GPU incompatível. O APK release não recebe essas dependências nem os modelos. A sonda não implementa pré-processamento facial nem altera o vídeo; a inferência ao vivo deverá associar resultados ao timestamp do quadro e manter saída protegida/fail-closed quando a inferência estiver ausente ou vencida. [Auditoria de alternativas, hashes e próximos gates](evidence/offline_face_models_runtime_audit_2026-12-06.md) e [sonda LiteRT](evidence/offline_face_models_runtime_probe_2026-12-06.md).

### Dependências diretas do Android

| Artefato | Versão fixada | Licença declarada no POM |
| --- | ---: | --- |
| AndroidX Media3 ExoPlayer/UI | 1.11.1 | Apache-2.0 |
| Kotlin Coroutines Android | 1.11.0 | Apache-2.0 |
| srtdroid-core | 1.10.1 | Apache-2.0; nativo SRT 1.5.7/MPL-2.0 e OpenSSL 3.5.1/Apache-2.0 |
| StreamPack core/SRT | 3.2.1 | Apache-2.0 |

O projeto é MIT; os avisos de terceiros estão em [THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md). O APK inclui a biblioteca nativa fornecida pelo AAR do srtdroid. FFmpeg 9.1 full/GPL-3.0 e OBS 33.0.3 são ferramentas externas instaladas no PC e não são redistribuídas pelo projeto. O grafo completo de dependências transitivas ainda precisa de SBOM/licenças automatizadas antes de uma decisão final de distribuição; por isso `ARCH-04` permanece aberto.

## Risco de transporte conhecido

Não assumir que uma conexão SRT é bidirecional no mesmo socket Android. O produto usa um socket de entrada em que o PC mantém o listener e o telefone conecta como caller; o retorno Android → OBS usa outro socket caller para um listener no PC/OBS. Ensaios anteriores mostraram que cancelar um `accept()` nativo bloqueado no telefone não libera o listener de forma confiável; por isso o app 0.8.9 remove esse caminho de entrada e deixa uma política única de retry na Activity. Em 2026-12-06, o fluxo físico S600L retomou após o listener PC ser encerrado e reiniciado; perda real de rede, concorrência prolongada e métricas de latência ponta a ponta ainda precisam de validação.

A implementação liga `Media3 decoder Surface → SurfaceTexture/OES → EGL/GLES shader → Surface do encoder StreamPack → SRT caller`. O shader usa identidade quando Original está selecionado e aplica os ajustes do perfil selecionado em GPU; a prévia é outra superfície EGL com os mesmos ajustes. O timestamp do decoder é aplicado somente à superfície de encode e os buffers de vértice/textura são reutilizados. A entrada sintética PC → NX809J demonstrou handshake, recepção e quadros chegando à ponte `SurfaceTexture`; o retorno SRT também chegou a uma fonte OBS. Em 2026-12-06, o mesmo caminho foi validado com a S600L física em 720p30, incluindo retomada após uma interrupção controlada da fonte. A idade pós-DirectShow já foi medida, mas o CSV de correlação PC↔Android ainda não foi validado durante streaming; a meta p95 ≤250 ms, a imagem visível da prévia, a recuperação após perda real de rede e o sincronismo de áudio continuam pendentes. StreamPack aceita fontes Surface; RootEncoder não oferece recepção SRT/listener segundo seu mantenedor e não é candidato para a entrada Android.

O Android 0.9.0 calcula FPS decodificados em janelas de 1 s e mede em janelas limitadas o tempo de parede de `updateTexImage`/leitura da matriz e das submissões EGL ao encoder e à prévia, exibindo p50/p95/p99 locais. Esses percentis foram lidos dinamicamente no NX809J durante o round-trip sintético PC → telefone → FFmpeg. O intervalo da submissão EGL inclui chamadas GL e `eglSwapBuffers`; não é duração pura de GPU, latência de transporte ou latência ponta a ponta; as faixas observadas estão em [TEST_RESULTS.md](TEST_RESULTS.md). Após erro/fim inesperado, a entrada SRT tenta até cinco reconexões com atraso de 1, 2, 4, 8 e 15 s; retries internos do Media3 foram desativados para não concorrer com a Activity. A saída para OBS aplica a mesma política após erro assíncrono ou fechamento do streamer; se a entrada não estiver pronta, aguarda os próximos quadros. Os controles **Parar** cancelam a respectiva agenda. O retry após o fechamento deliberado do receptor no limite dos 18 s não prova recuperação após interrupção independente; isso ainda precisa de ensaio.

O build 0.10.0 aplica controles EGL `brightness/contrast/saturation/gamma` com perfis Original (bypass), Natural, Pouca luz, Estúdio e Manual. O gamma manual varia de 0,50 a 2,00; o preset Pouca luz começa em 1,15 e os outros perfis usam 1,00. A textura de entrada é desenhada pelo mesmo shader para prévia e saída codificada; mudanças são enviadas à thread EGL e não reiniciam o transporte. Os presets são valores iniciais heurísticos, ainda não calibrados por carta de cor nem comparados A/B no OBS. O APK 0.10.0 compilou e foi instalado, mas a inspeção visual do fluxo com cada perfil segue pendente porque o aparelho estava bloqueado.

O código 0.9.1 acrescentou amostragem local, a cada 2 s durante uma sessão solicitada, da CPU do processo como fração da capacidade dos núcleos disponíveis, do PSS do app, da RAM disponível/total e do estado térmico do sistema. Usa [`Process.getElapsedCpuTime`](https://developer.android.com/reference/android/os/Process#getElapsedCpuTime()), [`Debug.getMemoryInfo`](https://developer.android.com/reference/android/os/Debug#getMemoryInfo(android.os.Debug.MemoryInfo)), [`ActivityManager.MemoryInfo`](https://developer.android.com/reference/android/app/ActivityManager.MemoryInfo) e [`PowerManager.getCurrentThermalStatus`](https://developer.android.com/reference/android/os/PowerManager#getCurrentThermalStatus()). Essas amostras foram lidas durante o round-trip do 0.9.2 e estão resumidas em [TEST_RESULTS.md](TEST_RESULTS.md). O PSS pode omitir alocações gráficas protegidas; GPU/NPU e bitrate real continuam sem medição.

O Android 0.9.2 exibe os contadores que já são produzidos pela ponte EGL para quadros recebidos, prévia e encoder. Os contadores têm ciclos de vida independentes (processo, Surface da prévia e Surface do encoder), portanto não devem ser subtraídos para estimar quadros perdidos. No 0.9.2, um ensaio recebeu 541 quadros H.264 1280×720 e o FFmpeg reportou DTS repetido. O 0.9.3 completou duas sessões sintéticas, recebeu 541 e 540 quadros, registrou 542 PTS crescentes em cada sessão e não emitiu aviso DTS; o contador de PTS ignorado ficou em zero. O fluxo 0.9.3 foi observado limpo nessas duas execuções, mas não se demonstrou que a guarda resolveu o aviso anterior, pois ela não chegou a atuar. A gravação OBS ainda precisa ser repetida na versão atual; a prévia teve submissões à Surface, mas a imagem não foi inspecionada visualmente.

### Tela apagada e processamento em segundo plano

O pipeline de vídeo ainda é proprietário da `MainActivity`; não há serviço de sessão em primeiro plano, e a continuidade com a tela apagada não foi demonstrada. A documentação Android classifica `connectedDevice` como candidato para interação contínua com dispositivo externo por rede, sujeito às permissões/pré-requisitos declarados; `mediaProcessing` tem limite normal de seis horas em cada período de 24 h e não deve ser usado como solução para transmissão ao vivo prolongada. O modo Doze suspende o acesso à rede e ignora wake locks, portanto nem um foreground service nem um wake lock, isoladamente, garantem SRT contínuo em Doze. Antes de declarar suporte com tela apagada, mover a propriedade da sessão para um serviço apropriado, limitar locks ao período ativo, expor uma notificação de sessão e testar suspensão/Doze com restauração do estado do aparelho. Referências: [tipos de foreground service](https://developer.android.com/develop/background-work/services/fgs/service-types), [mudanças Android 15 para media processing](https://developer.android.com/about/versions/15/changes/foreground-service-types), [Doze e App Standby](https://developer.android.com/training/monitoring-device-state/doze-standby) e [opções para manter o aparelho acordado](https://developer.android.com/develop/background-work/background-tasks/awake).

### Timestamps e medição de latência

Não subtrair `SurfaceTexture.timestamp` de `SystemClock.elapsedRealtimeNanos()`. O primeiro vem da origem da imagem; sua unidade é nanossegundos, mas a origem temporal depende do produtor e não é comparável genericamente entre origens ou execuções. Neste pipeline, o timestamp da textura é encaminhado como presentation timestamp para `eglPresentationTimeANDROID`; ele preserva a linha temporal de mídia do decoder, não prova que esteja no relógio monotônico de boot do Android. `elapsedRealtimeNanos()` é monotônico desde o boot e inclui deep sleep. O FPS local continua correto porque conta quadros e mede o intervalo usando somente esse relógio monotônico.

O harness do PC já associa um `frame_id` embutido no padrão de teste à origem e ao retorno usando QPC; isso mede a idade pós-DirectShow do pipeline, não a exposição do sensor nem o atraso de apresentação no monitor do OBS. Os scripts agora também calibram o relógio de parede do Android contra QPC antes e depois da janela, usando o menor RTT de sete amostras em cada ponto, e correlacionam buffer do player, estatísticas SRT e `frame_timing` com a série de idade numa janela de ±1 s. Cada linha registra a incerteza estimada. A sonda isolada encontrou cerca de ±15 ms, mas ainda falta validar o alinhamento durante streaming real. O ensaio físico Android 0.10.4 mediu idade pós-DirectShow p50/p95 de 295,6/445,3 ms; a meta p95 ≤250 ms continua sem passar. Mesmo com esses dados, ainda não há decomposição causal completa por etapa nem latência exposição→monitor; medir p50/p95, FPS, perdas e correlação sob streaming continua sendo requisito de M1/M10. Método e limites: [calibração PC↔Android](evidence/android_pc_clock_correlation_2026-12-06.md) e [ensaio físico 0.10.4](evidence/s600l_android_0.10.4_physical_latency_2026-12-06.md).

Hipótese de implementação a medir: SRT/MPEG-TS nas duas pernas. WebRTC continua como alternativa para comparação, não como decisão descartada. A decisão precisa incluir latência ponta a ponta, uso de CPU, cópias, áudio, reconexão, dependências e licenças.

## Comparativo de transporte (medições pendentes)

- **SRT direto** — `srtdroid` fornece socket SRT Android e já está integrado na entrada; StreamPack fornece a saída SRT pela superfície EGL. O OBS recebeu e gravou o fluxo sintético de ponta a ponta em MPEG-TS/H.264 durante 18 s, sem relay adicional. No caminho físico da S600L em 720p30, o p95 pós-DirectShow foi 328 ms e a primeira imagem levou 6,6 s; latência-alvo, recuperação, áudio e recursos ainda precisam passar antes de aprovar M1.
- **WebRTC/WHIP** — A documentação do OBS apresenta WHIP como publicação do OBS para um endpoint/serviço WHIP, com URL e bearer token; isso não corresponde a uma fonte WebRTC local nativa na cena do OBS. Para PC → Android e retorno Android → OBS, seria necessário implementar negociação e sinalização e adicionar um receptor compatível no OBS ou um relay. MediaMTX documenta WebRTC e SRT, mas sua inclusão acrescentaria um processo local, configuração e portas de serviço.
- **Direção provisória** — Continuar medindo SRT direto, já demonstrado no caminho PC → Android → OBS. Manter WebRTC como alternativa se a medição no aparelho não atingir as metas de latência/reconexão. Essa é uma inferência de integração; ainda não é uma decisão M1 nem substitui medições de latência, CPU, cópias, áudio e reconexão.
- **Android e rede local** — O app compila com SDK 37, mas atualmente aponta `targetSdk 35`; as proteções de rede local do Android 17/API 37 são obrigatórias para apps que também apontam target 37 ou superior. Antes de elevar o target, declarar e solicitar `ACCESS_LOCAL_NETWORK` em runtime e validar negação/revogação. Para target abaixo de 37, a documentação atual indica concessão implícita temporária; não adicionar a permissão antes da mudança de target.

## Contratos de dados

O frame que sai do agente deve transportar timestamp monotônico, dimensão, FPS/modo negociado, codec/formato e metadados de cor. O pipeline Android deve preservar timestamp, orientação e faixa, descartar quadros atrasados e limitar filas a 2–3 quadros. A saída leva timestamps compatíveis com o áudio e informa codec, resolução, FPS e bitrate efetivos.

## Fronteira dos componentes

- **Agente Windows:** captura UVC, controles UVC, HID de luz documentada, áudio UAC, descoberta/configuração local, envio ao telefone, diagnósticos e fonte sintética.
- **Aplicativo Android:** receiver de rede, decoder, frame pipeline, GPU/filtros/IA opcional, encoder e envio da composição final. Sem permissão de câmera e sem dependência de root.
- **OBS no PC:** consome a saída processada e é o ponto de validação visual e de latência.
- **Testes:** combinar fonte sintética reproduzível e testes físicos da S600L no USB do PC. Teste sintético nunca prova compatibilidade física UVC/HID.

## Critérios de aceitação por perfil

- MVP: 1080p30 por 30 min, ≥29,7 FPS, perda ≤1%, latência ponta a ponta p95 ≤250 ms e desvio A/V ≤50 ms.
- Meta: 1080p60 por 60 min, ≥59,4 FPS, perda ≤1%, latência p95 ≤150 ms em LAN cabeada e desvio A/V ≤50 ms.
- Avançado: avaliar 4K30 apenas se a câmera negociar esse modo; reportar 4K nativo separadamente de upscale.
- Proteção facial: nenhum frame cru na saída quando tracking estiver falho ou vencido; usar fallback opaco ou tela neutra.

## Referências

- [Media Foundation: captura UVC e Source Reader](https://learn.microsoft.com/en-us/windows/win32/medfound/audio-video-capture-in-media-foundation)
- [Android MediaCodec](https://developer.android.com/reference/android/media/MediaCodec)
- [Android SurfaceTexture.getTimestamp](https://developer.android.com/reference/android/graphics/SurfaceTexture#getTimestamp())
- [Android SystemClock.elapsedRealtimeNanos](https://developer.android.com/reference/android/os/SystemClock#elapsedRealtimeNanos())
- [Guia SRT do OBS](https://obsproject.com/kb/srt-protocol-streaming-guide)
- [Guia WHIP/WebRTC do OBS](https://obsproject.com/kb/whip-streaming-guide)
- [MediaMTX: publicação e leitura por protocolo](https://github.com/bluenviron/mediamtx/blob/main/docs/2-features/03-publish-and-read.md)
- [Android: permissão de rede local](https://developer.android.com/privacy-and-security/local-network-permission)
- [LocalSend: protocolo de descoberta e transferência](https://github.com/localsend/protocol/blob/main/README.md)
- [RootEncoder SrtStream](https://github.com/pedroSG94/RootEncoder/blob/master/library/src/main/java/com/pedro/library/srt/SrtStream.kt)
- [RootEncoder: discussão sobre receiver SRT](https://github.com/pedroSG94/RootEncoder/discussions/1979)
- [srtdroid: API SRT de baixo nível para Android](https://github.com/ThibaultBee/srtdroid)
