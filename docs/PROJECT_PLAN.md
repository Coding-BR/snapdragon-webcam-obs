# Plano mestre de execução

Este é o checklist oficial do projeto. Ele combina os requisitos aproveitáveis do PDF V3 com a arquitetura corrigida pelo usuário. O PDF prevê a S600L ligada ao Android; para este projeto, essa parte foi substituída: a webcam externa liga somente ao PC. O REDMAGIC recebe o vídeo do PC, processa e devolve o resultado para o PC/OBS.

## Estado atual

- Atualizado em **2026-12-06**. A contagem das caixas deste arquivo foi conferida: **10/87 concluídas; 77 abertas**. Concluídas: `ARCH-01`, `ARCH-02`, `ARCH-03`, `WIN-01`, `WIN-02`, `WIN-03`, `WIN-06`, `AND-01`, `SPIKE-01` e `SPIKE-03`. A EMEET S600L já completou um round-trip físico PC → NX809J → OBS em 720p30 e retomou após uma interrupção controlada; os critérios de latência/timestamps e estabilidade longa ainda impedem marcar novas caixas.
- **Sessão Android visível 0.10.7 — 2026-12-06:** a Activity mantém a tela ligada enquanto entrada ou retorno estiver solicitado, removendo a flag ao parar ou esgotar reconexões. Build `versionCode=35` instalada no NX809J. O aparelho permaneceu em `NotificationShade`/tela bloqueada, portanto não houve validação em execução; a flag não promete reprodução em background ou com tela apagada. Nenhuma caixa marcada; total **10/87**. [Implementação e evidência](evidence/android_visible_session_0.10.7_2026-12-06.md).
- **Modelos faciais: assinatura e grafo auditados — 2026-12-06:** o detector recebe `128×128` e produz 896 caixas/pontuações; landmarks recebe recorte `256×256` e produz 478 pontos; blendshapes recebe 146 pontos e retorna 52 classes. A fonte oficial confirma que o metadata geométrico separado só é usado para saída 3D opcional, então a trilha de máscara 2D não depende dele. Anchors, pré/pós-processamento e ROI ainda precisam ser reproduzidos; pesos ficam fora da variante main/release e a debug os usa apenas na sonda. `FACE-01` continua aberto, total **10/87**. [Assinaturas, fontes e próximos gates](evidence/offline_face_models_runtime_audit_2026-12-06.md).
- **Sonda LiteRT debug 0.10.8 — 2026-12-06:** no NX809J, a inferência sintética em CPU (quatro threads, cinco chamadas/modelo) deu p95 2,78 ms no detector, 3,26 ms em landmarks e 0,14 ms em blendshapes. `CompatibilityList` indicou GPU incompatível; não se inferiu uso de NPU. A sonda usou tensores zero: sem detecção real, processamento de quadros ou medição térmica. O script passou após corrigir a leitura CRLF e o broadcast no ADB root. Nenhuma caixa marcada; total **10/87**; `FACE-01` permanece aberto. [Medições, correção e próximos gates](evidence/offline_face_models_runtime_probe_2026-12-06.md).
- **Carga SRT sintética no Wi‑Fi — 2026-12-06:** 30 s por perfil. Idade p95 720p30/1,8 Mb/s **314,9 ms**, 1080p30/1,8 **399,0 ms**, 1080p30/8 **348,1 ms**. No último, entrada observada 8,61 Mb/s, RTT p95 11/10 ms, fila p95 75/1 ms e zero perdas; não há sinal de saturação até essa carga, mas não foi medido throughput máximo. Buffer do player p95 311–473 ms é candidato, ainda sem causalidade comprovada. A captura física 1080p não abriu porque a S600L estava ocupada. Nenhuma caixa marcada; total **10/87**. [Método, números e próximos passos](evidence/srt_wifi_synthetic_load_0.10.8_2026-12-06.md).
- **Diagnóstico do catch-up e latência SRT — Android 0.10.9:** telemetria debug ampliada e quatro rodadas sintéticas 1080p30/8 Mb/s a 20/25/30 ms por perna. A 30 ms, o catch-up baixou o buffer inicial de 580 para 82 ms; depois o buffer ficou em ~110–140 ms, mas a idade p50/p95 permaneceu **312,5/331,9 ms**. 20 ms deu p95 de 322,3 e 325,0 ms em duas rodadas, com pequena melhora não consistente; uma teve um descarte e a outra aumento gradual da idade. 25 ms teve quatro descartes e p95 517,3 ms, com pico de 1,7 s. **30 ms continua padrão**; nenhum perfil atingiu p95 ≤250 ms. Nenhuma caixa marcada; total **10/87**. Próximo diagnóstico: correlacionar PTS e tempo de render Media3 com a fonte PC e o retorno, sem alterar o transporte. [Medições, limites e método](evidence/srt_player_catchup_latency_0.10.9_2026-12-06.md).
- **Atribuição por quadro Media3 — Android 0.10.10:** corrigido acesso ao player fora da thread principal e a correlação do harness para respeitar o PTS rebaseado do encoder. Ensaio sintético 1080p30/8 Mb/s por 30 s associou 182/231 callbacks a IDs de retorno; idade p50/p95 **309,4/433,4 ms**. Origem→callback Media3 ficou em **169,7/282,5 ms** e callback→retorno em **138,0/156,8 ms**. Um pico entre 12–16 s concentrou-se antes do callback; SRT teve zero perdas e RTT p95 abaixo de 10 ms. O recorte temporal agrega rede de entrada, demux, buffer e decodificação, portanto ainda não prova qual subetapa causa o atraso. Nenhuma webcam, áudio ou mídia gravada foi usada; meta p95 ≤250 ms aberta, checklist **10/87**. [Correções, método, números e próximos passos](evidence/media3_frame_metadata_probe_0.10.10_2026-12-06.md).
- **Buffer junto ao callback — Android 0.10.11:** snapshots thread-safe do buffer total Media3 e `LoadControl` foram anexados às amostras de PTS, incluindo idade da telemetria. Em 1080p30/8 Mb/s, idade fonte→PC p50/p95 **340,0/409,0 ms**; estágio origem→callback **201,3/265,2 ms**, callback→PC **136,2/151,5 ms**. Em 133 callbacks com snapshots ≤1,5 s, buffer total p50/p95 **148/253 ms** e `LoadControl` **115/118 ms**. Na janela de 12–16 s, a idade e o buffer total aumentaram juntos, mas a amostragem não prova causalidade. Nenhuma webcam, áudio ou mídia gravada foi usada; checklist **10/87**. Próximo: teste sintético controlado com limite menor de buffer e mesma configuração SRT, revertendo se estabilidade/p95 piorarem. [Medição, limites e plano](evidence/player_buffer_callback_correlation_0.10.11_2026-12-06.md).
- **Experimento de buffer 80 ms rejeitado — Android 0.10.12/0.10.13:** em ensaios sintéticos sequenciais 1080p30/8 Mb/s/30 ms, 80 ms deu idade p50/p95 **541,9/817,2 ms**, buffer Media3 **219/629 ms**, fila SRT de entrada p95 **339 ms** e 53 pares `BUFFERING→READY`. Após restaurar 120 ms, a idade foi **334,3/449,9 ms**, buffer **142/222 ms**, fila **68 ms** e 14 pares. A rede também variou, portanto não se atribui causalidade completa ao limite; 80 ms foi descartado e 120 ms permanece no 0.10.13. Sem mídia física; meta p95 ≤250 ms aberta, checklist **10/87**. [Comparação, caveats e decisão](evidence/loadcontrol_buffer_80ms_ab_0.10.12_0.10.13_2026-12-06.md).
- **Entrada RTSP experimental 0.10.4 — 2026-12-06:** duas rodadas sintéticas RTSP/RTP-TCP tiveram p50/p95 296,9/368,9 e 295,2/371,3 ms; buffer p95 do player 630/643 ms. As duas rodadas SRT estáveis tiveram p95 324,5/330,9 ms e buffers p95 440/342 ms; uma terceira rodada SRT, com pico, também foi preservada na comparação. RTSP não melhora p95, buffer ou o limite ≤250 ms; permanece experimental e SRT continua padrão. O harness normaliza apenas o nome de sessão em branco do SDP do MediaMTX para o parser Media3. Nenhuma caixa marcada; total **10/87**. [Método, resultados e decisão](evidence/rtsp_media3_input_comparison_0.10.4_2026-12-06.md).
- **Round-trip físico S600L no Android 0.10.4 — 2026-12-06:** 913 quadros pareados em 30 s (~29,90 FPS); idade pós-DirectShow p50/p95 **295,6/445,3 ms**, primeira imagem em 7,9 s. O p95 subiu depois de 20 s; RTT/fila SRT permaneceram baixos e não houve perda. Amostras do player subiram a 236–252 ms próximo da elevação, mas a correlação temporal é aproximada e não prova causa. A webcam ficou por USB somente no PC; o teste não gravou mídia. A meta ≤250 ms não passou; nenhuma caixa marcada, total **10/87**. [Evidência e próximos diagnósticos](evidence/s600l_android_0.10.4_physical_latency_2026-12-06.md).
- **Empacotamento** — `:app:assembleRelease` compila, mas produz APK não assinado (`app-release-unsigned.apk`); configurar assinatura de distribuição segue pendente. Isso não altera o APK debug exercitado no NX809J.
- **Receptor multicast Android 0.10.5 — 2026-12-06:** o socket agora resolve a interface pela rede ativa do `ConnectivityManager` e entra no grupo nessa interface de forma explícita; foi adicionada `ACCESS_NETWORK_STATE`. `assembleDebug` passou e a build (`versionCode=33`) foi instalada. A validação dinâmica não foi concluída: o telefone entrou em `Dozing` com `mDreamingLockscreen=true` antes do reteste do APK 0.10.5. Uma tentativa anterior mostrou “Nenhum agente detectado”, mas não confirma se a causa era o sender, a interface ou a rede. Nenhuma caixa marcada; total **10/87**. [Implementação e diagnóstico pendente](evidence/pc_discovery_android_interface_0.10.5_2026-12-06.md).
- **Enumeração de áudio S600L — 2026-12-06:** DirectShow expôs `Microfone (EMEET SmartCam S600L)` e formatos PCM de 8/16 bits, mono/estéreo, 8–96 kHz; não houve captura. `WIN-07` e `SPIKE-06` continuam abertos porque timestamp, duração e sincronismo não foram medidos e a rota ainda não foi escolhida. Nenhuma caixa marcada; total **10/87**. [Formatos e limites](evidence/s600l_audio_endpoint_enumeration_2026-12-06.md).
- **Instrumentação SRT e idade do quadro — 2026-12-06:** a coleta foi exercitada no NX809J 0.10.3 por sessão sintética e física. Os dois harnesses agora resumem RTT/fila/perdas/retransmissões por direção e gravam `srt_link_samples.csv`; a variação absoluta da idade de quadro continua no CSV separado. RTT-sample EWMA não é jitter de pacotes; a idade varia no pipeline inteiro. [Evidência e limites](evidence/srt_latency_jitter_nx809j_0.10.3_2026-12-06.md). Nenhuma caixa marcada; total **10/87**.
- **Correlação do relógio PC↔Android implementada — 2026-12-06:** os harnesses sintético e físico calibram o epoch Android contra QPC do PC em sete amostras no início e no fim, usando um shell ADB persistente; `android_pc_clock_correlation.csv` alinha buffer do player, eventos SRT e `frame_timing` com p50/p95 da idade dos quadros em ±1 s, com incerteza estimada por linha. A calibração isolada encontrou RTT mínimo de 28,58 ms (±15,29 ms), mas não houve streaming durante essa verificação. Nenhuma caixa foi marcada; total **10/87**. [Método, verificações e limitações](evidence/android_pc_clock_correlation_2026-12-06.md).
- **Auditoria do live edge do Media3 — 2026-12-06:** a documentação oficial diz que streams progressivos não têm janela live móvel; o código `ProgressiveMediaSource` da versão fixada 1.11.1 cria `SinglePeriodTimeline` com `isDynamic=false`, embora preserve `isLive=true`. Portanto, mudar apenas `MediaItem.LiveConfiguration` ou reduzir novamente `LoadControl` não implementa catch-up. SRT permanece como transporte; o próximo experimento deve medir a correlação na entrada atual e, então, comparar uma fonte SRT com fila limitada/live edge implementado contra a referência. Nenhuma tarefa foi marcada; total **10/87**. [Fontes, análise e hipótese de implementação](evidence/media3_progressive_live_edge_audit_2026-12-06.md).
- **Latência física/sintética no 0.10.3 — 2026-12-06:** dois round-trips físicos da S600L a 30 ms por perna deram p50/p95 **306,8/424,2 ms** e **310,3/625,2 ms**; o sintético de 30 s deu **310,5/329,6 ms**. A segunda captura física teve picos de RTT/filas SRT e buffer Android junto dos picos de idade; todos os contadores de perda/retransmissão ficaram em zero. A meta p95 ≤250 ms segue aberta; nenhuma caixa marcada; total **10/87**.
- **Estudo inicial WebRTC — 2026-12-06:** SDK Android m150 tem API de textura GL potencialmente compatível com EGL, mas o PC não tem emissor nem sinalização SDP/ICE prontos; GStreamer e `aiortc`/PyAV não estão disponíveis nesta máquina. A licença do repositório difere da licença declarada no POM do AAR e requer auditoria do binário. SRT permanece referência; `SPIKE-02` segue aberto e nenhuma caixa mudou. [Fontes, limites e desenho da prova](evidence/webrtc_transport_spike_2026-12-06.md).
- **Perfis de imagem EGL 0.9.9 — 2026-12-06:** shader no NX809J agora oferece Original (bypass de ajustes), Natural, Pouca luz, Estúdio e Manual; controles de brilho, contraste e saturação atualizam prévia e encoder sem reiniciar SRT. Build e instalação passaram. Inspeção visual da prévia/OBS, calibragem, comparação A/B e ensaio térmico ainda faltam; nenhuma caixa foi marcada e o total permanece **10/87**.
- **Condição Wi‑Fi observada — 2026-12-06:** leitura ADB sem sessão de vídeo: NX809J associado a 5745 MHz/5 GHz/802.11ac; TX/RX informados de 866/585 Mb/s. São taxas de enlace, não throughput. SSID/BSSID/IP/MAC omitidos. Repetir ensaio físico na mesma topologia USB-PC → telefone → OBS para comparar com o baseline 2,4 GHz; [leitura e limites](evidence/nx809j_wifi_link_probe_2026-12-06.md). Nenhuma caixa mudou.
- **Latência física da S600L — 2026-12-06:** com a câmera USB só no PC, 720p30, Android 0.9.7 e SRT 30 ms por perna, o medidor recebeu 914 IDs pareados em 30 s (~30 FPS). Idade pós-DirectShow p50/p95 **297,3/328,0 ms**; a primeira imagem apareceu 6,6 s após iniciar o app. O telefone reportou Wi‑Fi 2,4 GHz/canal 11; não foi feito benchmark de banda máxima. LocalSend usa descoberta multicast e transferência de arquivo HTTP(S), então não substituirá o streaming; sua descoberta pode ser uma investigação separada. A meta p95 ≤250 ms não passou e `SPIKE-04` continua aberto. [Método e evidência](evidence/s600l_android_0.9.7_physical_latency_2026-12-06.md).
- **Medição inicial de atraso (supersedida) — 2026-12-06:** a primeira sonda do 0.9.6 usou buffering padrão no receptor FFmpeg e estimou p50 805,3/p95 851,8 ms a 30 ms. Esses resultados e a comparação antiga entre 20/30/40/60 ms não devem orientar a escolha do perfil. [Histórico e correção](evidence/synthetic_latency_profile_comparison_2026-12-06.md).
- **Recalibração da latência sintética — 2026-12-06:** o receptor usa `+nobuffer`/`low_delay`. No 0.9.7, duas medições a 30 ms deram p50/p95 agregados 300,7/330,1 ms (817 amostras estáveis); duas a 25 ms deram 296,1/329,6 ms (814 amostras), sem ganho consistente. 20 ms piorou para 375,9/394,8 ms. Duas variantes 0.9.8 reduziram o buffer Android: teto de 60 ms foi instável (485,4/693,4 ms, erro/reconexão); teto de 100 ms não melhorou (314,4/329,7 ms estáveis). Ambas foram descartadas e o NX809J restaurado ao 0.9.7. O player SRT progressivo relata `live=true`, `dynamic=false` e live offset indisponível; o próximo trabalho é `SPIKE-02` para comparar uma rota com live edge real. Meta MVP p95 ≤250 ms não atingida; nenhuma caixa foi marcada. [Recalibração, experimentos e diagnóstico](evidence/synthetic_latency_profile_comparison_2026-12-06.md).
- **Catch-up antecipado — 2026-12-06:** a variante 0.9.8 também não melhorou: p50/p95 estáveis 311,9/338,8 ms contra 300,7/330,1 ms na referência 0.9.7. Restaurado. Os três experimentos reforçam que precisamos medir/substituir a ingestão progressiva para aproximar a reprodução do live edge; `SPIKE-02` continua prioritário. Nenhuma caixa marcada. [Resultados e evidências](evidence/synthetic_latency_profile_comparison_2026-12-06.md).
- **Dica da porta de retorno — 2026-12-06:** o app 0.9.7 (`versionCode=25`) sugere UDP 9999 para o OBS e identifica UDP 9998 como entrada PC → telefone. Build, instalação e round-trip físico S600L PC → NX809J → OBS passaram; a tela do app ainda não foi inspecionada visualmente. As portas permanecem configuráveis e nenhuma regra de Firewall foi alterada. Nenhuma caixa foi marcada; total **10/87**.
- **Round-trip físico 0.9.7 e repetição de latência — 2026-12-06:** a EMEET S600L USB no PC completou 18 s até o OBS a 1280×720/30; OBS teve 6/6 hashes distintos e o Android confirmou entrada/prévia/encoder/saída. A tela do app não foi inspecionada visualmente; um reteste físico posterior no 0.9.7 confirmou a saída em pé a 0° e não reproduziu a inversão relatada. Duas medições sintéticas de 30 ms deram p50/p95 agregados 300,7/330,1 ms; 20 ms ficou pior em 375,9/394,8 ms. Nenhuma caixa mudou; meta p95 de 250 ms ainda não atingida. [Round-trip 0.9.7](evidence/s600l_android_0.9.7_physical_roundtrip_2026-12-06.md), [latência](evidence/synthetic_latency_profile_comparison_2026-12-06.md).
- **Round-trip físico 0.9.6 — 2026-12-06:** EMEET S600L USB somente no PC, DirectShow MJPEG 1280×720@30 e SRT a 30 ms por perna. O primeiro ensaio, com rotação 180°, entregou 891 quadros em 29,20 s (~30,48 FPS), mas a inspeção visual no OBS mostrou a cena invertida. O padrão foi corrigido para 0° e um novo ensaio integrado de 36 s confirmou a orientação correta; OBS recebeu 8/8 amostras distintas em 1280×720 e ~30 FPS, com entrada/prévia/encoder Android e saída SRT ativa. Nenhuma imagem, vídeo ou áudio foi salvo; a coleção temporária e a configuração de áudio do OBS foram restauradas. Latência física, áudio e estabilidade longa seguem abertos. Nenhuma caixa mudou; evidências: [orientação confirmada](evidence/s600l_android_0.9.6_orientation_fix_2026-12-06.md) e [primeiro round-trip](evidence/s600l_android_0.9.6_physical_roundtrip_2026-12-06.md).
- **Baixa latência e orientação — 2026-12-06:** Android 0.9.4 (`versionCode=22`, SHA-256 `AE060001A6EF6A69432174DE92057206C858F96E42912C9829FD3CB4FCF19736`) passou por um round-trip físico da S600L em 720p30 durante 60 s, com OBS a 30 FPS e 8/8 amostras distintas. `latency=60000` (60 ms) foi usado nas duas pernas; o Media Source do OBS usou `buffering_mb=0`. O player agora aplica teto de fila de 250 ms, contornando o piso de 500 ms do `DefaultLoadControl` padrão. Um frame sintético com contador no topo confirmou a orientação correta no retorno. A idade nominal do frame sintético foi estimada em 156 ms desde a abertura SRT do telefone; os relógios PC/telefone não foram calibrados entre si, então não é uma medição precisa e não mede a exposição da webcam. Ping ICMP PC→telefone: 5/5 respostas, 23–99 ms (média 72 ms), não equivalente ao RTT SRT. A fila reportada por `totalBufferedDuration` ficou p50 557 ms/p95 632 ms, portanto esse contador não deve ser tratado como latência ponta a ponta. A imagem da S600L não foi salva nem inspecionada visualmente. `SPIKE-04` permanece aberto; nenhuma caixa mudou. Evidência: [teste de baixa latência e orientação](evidence/s600l_low_latency_orientation_2026-12-06.md).
- **Correção da orientação física — 2026-12-06:** a inspeção visual confirmou que `hflip,vflip` (180°) deixava a cena invertida. `pc_agent.ps1 -Mode camera` e as sondas físicas agora usam 0° por padrão; `-CameraRotationDegrees 180` continua disponível para instalações que precisem inverter. O teste integrado PC → NX809J → OBS confirmou visualmente a orientação correta em 720p30. Um ensaio intermediário falhou antes de criar a cena no OBS; o ensaio seguinte passou e restaurou os arquivos temporários. Nenhuma caixa mudou. Evidência: [correção visual da orientação](evidence/s600l_android_0.9.6_orientation_fix_2026-12-06.md).
- **Rota física com rotação e telefone — 2026-12-06:** com o mesmo agente 180°, a S600L percorreu PC → NX809J 0.9.4 → receptor FFmpeg no PC. O Android registrou entrada 1280×720, prévia, submissões ao encoder e saída aberta/em streaming; o receptor descartou 450 quadros H.264 1280×720 em 15 s. Não houve `player_error`; após o fim configurado do agente apareceu uma falha de socket de encerramento. Nenhuma imagem/áudio foi gravada. O novo ensaio automatizado do OBS continua bloqueado pela recuperação de inicialização; inspeção visual da orientação permanece pendente. Nenhuma caixa mudou. Evidência: [retorno físico S600L via telefone](evidence/s600l_phone_return_ffmpeg_probe_2026-12-06.md).
- **S600L física — medição inicial em 2026-12-06:** Windows/DirectShow enumerou a câmera com ID local derivado por hash, igual em duas enumerações; nenhum número de série foi publicado. FFmpeg 9.1 negociou MJPEG 1280×720@30, 1920×1080@30 e 1920×1080@60, todos próximos da taxa solicitada em capturas de 8 s descartadas. O modo 3840×2160@30 anunciou-se, mas o pipeline FFmpeg local atingiu ~16 FPS em 8 s e reportou buffer cheio/quadros descartados. Isso limita essa configuração do PC/FFmpeg e não prova incapacidade da câmera. Não houve tráfego pelo telefone/OBS, teste de áudio, latência ou execução prolongada; detalhes em [evidência S600L](evidence/s600l_pc_capture_probe_2026-12-06.md).
- **Round-trip físico S600L — 2026-12-06:** uma execução de 18 s validou vídeo MJPEG 1280×720@30 pela entrada SRT do NX809J 0.9.3, composição/encoder Android e fonte ativa no OBS a ~30 FPS. Uma execução de 36 s parou o listener com pausa configurada de 5 s; o reinício ocorreu 7,4 s depois da parada inicial. O Android registrou falha de transporte e retomada, e o OBS recebeu cinco quadros distintos após a reinicialização (8/8 amostras distintas no total). Áudio ficou isolado e não houve arquivo de mídia. Sem latência ponta a ponta correlacionada, áudio sincronizado ou duração longa; nenhuma caixa adicional foi marcada. [Evidência completa](evidence/s600l_phone_obs_roundtrip_2026-12-06.md).
- Arquitetura do produto e especificação V3 revisadas e reconciliadas: concluído.
- Reteste dinâmico do APK 0.8.5 em **2026-12-02**: o PC enviou 539 quadros sintéticos em 18 s; o NX809J recebeu e decodificou o fluxo, submeteu quadros ao encoder e abriu a saída SRT; a gravação OBS confirmou H.264 1280×720/30 com hashes variáveis. O MP4 foi apagado porque continha AAC das entradas globais do OBS. Isso confirma o caminho sintético pelo software, mas não fecha `SPIKE-04`: latência correlacionada, recuperação e rota de áudio continuam pendentes.
- **BUILD-03** — Android 0.9.0 (`versionCode=18`) compila e está instalado no NX809J/API 36. A entrada usa PC listener → telefone caller após logs mostrarem `accept()` bloqueado e conflito de porta no papel inverso; retries internos do Media3 foram desativados e a Activity mantém a política. O ensaio dinâmico de 18 s recebeu 541 quadros H.264 1280×720 no receptor FFmpeg do PC (~30,1 FPS) e leu percentis EGL no aparelho. O receptor terminou no limite planejado e provocou uma tentativa de retorno; isso não prova recuperação após uma falha independente. O retorno desta versão ainda não foi repetido no OBS; uma gravação OBS sustentada existe para a versão 0.8.5. `AND-02` e `AND-09` permanecem abertos.
- Código atual **0.9.1** (`versionCode=19`) compilou com coleta local a cada 2 s do percentual de CPU do processo em relação à capacidade total dos núcleos disponíveis, PSS do app, RAM disponível/total e estado térmico. GPU/NPU não são lidos; PSS pode omitir alocações gráficas protegidas. APK SHA-256 `D3B70E654900DE1AC2C8E2F597C66B3CB888EAF146BAB57E0389E40A1C96CEAC`, 24.707.599 bytes. `adb install -r` foi bem-sucedido no NX809J/API 36; a coleta ainda não foi observada em execução. `AND-10` permanece aberto e nenhuma caixa foi marcada.
- Android **0.9.2** (`versionCode=20`) adiciona contadores visíveis de quadros observados na ponte EGL e submetidos à prévia e ao encoder; o ensaio exige também H.264 recebido e amostras de recursos. Build e instalação passaram; SHA-256 `4C7F71755FFE557DE450B052004EB98E3D7C1D593F04451F6ECC4A7D75D3C067`. O ensaio dinâmico posterior confirmou round-trip e telemetria, mas encontrou DTS repetido, detalhado abaixo e em [TEST_RESULTS.md](TEST_RESULTS.md). Os contadores têm janelas independentes e não estimam perda de rede.
- Android **0.9.2** (`versionCode=20`) completou um round-trip sintético de 18 s: o PC recebeu 541 quadros H.264 1280×720 a 29,97 FPS, e a telemetria local registrou CPU, PSS, RAM, estado térmico e submissões EGL. A saída decodificou, mas o log FFmpeg reportou DTS repetido (`311 >= 311`) por volta de 10,24 s. O script anterior não considerava esse aviso fatal; o resultado funcional não valida uma linha temporal limpa. Métricas, limitações e logs locais estão em [TEST_RESULTS.md](TEST_RESULTS.md).
- Android **0.9.3** (`versionCode=21`) adiciona detecção de PTS repetido/retrocedido em `SurfaceTexture`, mantém a prévia atualizada, pula quadros não monotônicos no encoder e registra a contagem. Duas sessões sintéticas de cerca de 18 s passaram PC → NX809J → FFmpeg: 541 e 540 quadros H.264 1280×720 recebidos; cada sessão teve 542 amostras PTS monotônicas, zero descartes pelo filtro e nenhum aviso DTS. CPU/memória/térmica e métricas EGL apareceram em runtime. O DTS repetido visto no 0.9.2 não se reproduziu, mas, como o filtro não descartou quadros, não se demonstrou que ele causou o resultado limpo; a origem do aviso anterior continua sem causa confirmada. Build, instalação, análise estática e ensaios dinâmicos passaram. APK SHA-256 `3A78E7A61E8B4FF6AFBA416CF257778BF0A206C35D8F29C475990F286643E321`. Evidências e limites em [TEST_RESULTS.md](TEST_RESULTS.md) e [resumo sanitizado](evidence/android_0.9.3_roundtrip_summary.md). Nenhuma tarefa foi marcada.
- **Tela apagada** — A sessão ainda pertence à `MainActivity` e não tem serviço em primeiro plano; continuidade com tela apagada não foi comprovada. O tipo Android `mediaProcessing` tem limite normal de 6 h/24 h, e Doze pode suspender a rede e ignorar wake locks. Um `connectedDevice` service pode se encaixar na comunicação contínua com o PC, mas precisa cumprir os pré-requisitos de permissão e a sessão deve pertencer ao serviço. Não declarar suporte em segundo plano até implementar e testar esse ciclo de vida. Fontes oficiais e limites em [ARCHITECTURE.md](ARCHITECTURE.md#tela-apagada-e-processamento-em-segundo-plano).
- Protótipo Camera2 anterior: compilado e instalado como experimento, mas obsoleto para o fluxo acordado. Não conta como captura, processamento ou transmissão do MVP.
- O **0.9.3** completou duas sessões sintéticas PC → NX809J → FFmpeg com vídeo 1280×720 e PTS crescentes. O DTS repetido observado uma vez no 0.9.2 não reapareceu; como o guard PTS não foi acionado, a causa daquele evento segue aberta. Em 02/12, uma integração sintética sem gravação confirmou seis amostras OBS distintas a 1280×720, `PLAYING`, ~30 FPS e retorno aberto/em streaming. Em 06/12, a S600L completou o caminho físico até o OBS em 720p30, e uma interrupção controlada de cinco segundos foi seguida por falha de transporte, retomada do player e cinco quadros OBS distintos pós-reinício. O ensaio sintético 0.10.10 validou a calibração PC↔Android e a correlação PTS/ID com streaming ativo; a atribuição equivalente durante o round-trip físico ainda não foi medida. Áudio e visualização direta da prévia também não foram validados. `SPIKE-04` continua aberto. Evidências: [integração sintética](evidence/android_0.9.3_obs_integration_2026-12-02.md), [round-trip físico](evidence/s600l_phone_obs_roundtrip_2026-12-06.md) e [método de correlação](evidence/android_pc_clock_correlation_2026-12-06.md).
- Estado do transporte em 02/12/2026: entrada e retorno SRT foram exercitados na LAN com padrões sintéticos; o APK 0.9.0 completou round-trip até FFmpeg e a versão 0.8.5 foi gravada pelo OBS. O PC decodificou H.264 em 1280×720 e 720×1280 nos ensaios anteriores; `MediaMetrics` identificou `c2.qti.avc.encoder`, `hardware=1`. Esses resultados confirmam vídeo variável, mas não medem latência ponta a ponta nem sincronismo; recuperação após falha independente e áudio seguem sem prova. Nenhuma regra do Firewall foi alterada. Ver [TEST_RESULTS.md](TEST_RESULTS.md).
- Unidade de latência: a URL SRT usa microssegundos nos dois lados (`120 ms` = `latency=120000`). O `srtdroid 1.10.1` converte o valor da URL para milissegundos ao configurar a opção nativa; `latency=120` vira `0 ms` por divisão inteira. Os scripts do PC e os exemplos Android devem manter o valor em microssegundos. Corrigir essa configuração não provou nem resolveu, por si só, o handshake SRT.
- Timestamps: não comparar diretamente `SurfaceTexture.timestamp` com `SystemClock.elapsedRealtimeNanos()`. O timestamp da textura usa a linha temporal fornecida pelo produtor/decoder e é preservado como PTS de saída; o relógio monotônico é usado para medir FPS local. Latência ponta a ponta exige identificar/correlacionar quadros e mapear os relógios independentes do PC e Android, registrando também a incerteza. Referências oficiais e método estão em `docs/ARCHITECTURE.md`.
- Transporte em prova: a topologia 0.9.3 percorreu PC listener → telefone caller → FFmpeg e foi confirmada numa fonte OBS ativa. A S600L também completou o round-trip físico 720p30 e retomou após reinício controlado do listener; o OBS recebeu novos quadros. Essa única recuperação ainda não cobre perda real de rede. Falta medir latência ponta a ponta e cópias, definir áudio e comparar com WebRTC antes da decisão de M1. Dependências atuais: AGP 9.2.1/Kotlin 2.4.10/SDK 37.
- Progresso rastreável: **10 de 87 tarefas concluídas**. M0: 3/5; M1: 2/7; M2: 4/9; M3: 1/10; M4: 0/6; M5: 0/6; M6: 0/8; M7: 0/6; M8: 0/8; M9: 0/7; M10: 0/8; M11: 0/7.
- Próximo trabalho: numa sessão desbloqueada, rodar primeiro a medição sintética com o APK 0.10.6 e confirmar o CSV de correlação, a latência de recepção SRT negociada e o atraso TSBPD junto da idade dos quadros; depois repetir com a S600L USB somente no PC. Usar o resultado para localizar o atraso sem atribuir causa por proximidade temporal. Em seguida, prototipar e comparar um caminho de ingestão SRT com descarte de amostras vencidas/live edge real, preservando SRT como baseline e sem assumir que a troca de transporte resolve o atraso. Manter p95 ≤250 ms, áudio/sincronismo, perda real de rede e estabilidade prolongada abertos. M9–M10 continuam em andamento; filtros e efeitos (M5–M8) entram após estabilizar e medir o fluxo.
- A webcam EMEET S600L está disponível e permanece conectada somente ao PC. O primeiro fluxo físico e a retomada após interrupção passaram em 720p30; metas de duração, latência e qualidade continuam pendentes.

## Caminho crítico imediato

Este roteiro orienta a próxima sessão; os IDs do checklist abaixo continuam sendo a fonte oficial das caixas e não criam tarefas extras.

1. **Completar M1 de ponta a ponta.** O PC → NX809J → OBS foi confirmado com vídeo sintético sustentado, e `SPIKE-03` está concluído. A calibração PC↔Android já foi implementada; falta exercitar o novo CSV durante streaming, atingir a meta de latência, provar reconexão sob perda real e definir a rota de áudio antes de fechar os critérios de transporte.
2. **Provar a prévia e o processamento no Android.** A telemetria confirma quadros recebidos no `SurfaceTexture` e nenhuma falha EGL registrada, mas a prévia não foi inspecionada visualmente neste reteste. Confirmar a imagem numa sessão autorizada e medir FPS efetivo; não inferir visibilidade apenas do estado `isPlaying`.
3. **Completar a medição do retorno no OBS.** A gravação OBS recebeu H.264 1280×720/30 com quadros variáveis durante o fluxo sustentado. Falta validar a nova correlação Android↔PC com streaming ativo, relacionar idade dos quadros à apresentação no OBS e registrar a recuperação após uma queda de rede real.
4. **Completar os critérios de transporte de M1.** Exercitar reconexão e queda de rede, comparar alternativas com medições, validar uma rota de áudio e fixar versão/licenças/topologia. Só então marcar ARCH-04 e os SPIKEs aplicáveis e encerrar o marco.
5. **Construir M2–M4 sobre a prova.** Melhorar o agente do PC, concluir o pipeline Android e integrar OBS/áudio. Usar fonte sintética para repetição determinística e validar também com a S600L física no USB do PC.
6. **Adicionar recursos em camadas.** Implementar M5 filtros; M6 rastreamento/efeitos 2D fail-closed; M7 IA local opcional; M8 efeitos 3D. Cada camada precisa de bypass/fallback, métricas e evidência no vídeo que chega ao OBS.
7. **Validar a webcam física e publicar.** Concluir M9/M10 com a S600L conectada somente ao PC. Fechar M11 com build limpo, instalação documentada, licenças e publicação reproduzível.

## Roteiro executivo em ordem

| Marco | Estado | Critério para avançar |
| --- | --- | --- |
| M0 — Requisitos e arquitetura | Parcial (3/5) | Transporte decidido e requisitos do MVP fechados. |
| M1 — Prova de transporte | Em andamento (2/7) | Fluxo sintético e físico chegam ao OBS; falta medir latência/timestamps, áudio e comparar alternativas. |
| M2 — Agente Windows | Em andamento (4/9) | Captura S600L 720p30 chega ao telefone/OBS e recupera após queda; falta validar timestamps monotônicos, backend e ciclo de vida completo. |
| M3 — App Android | Em andamento (1/10) | Receiver, compositor, encoder e ciclo de vida demonstrados no dispositivo. |
| M4 — OBS e áudio | Em andamento (0/6) | Vídeo físico e retomada foram demonstrados; áudio, sincronismo e critérios de qualidade ainda não foram medidos. |
| M5 — Filtros clássicos | Não iniciado (0/6) | Bypass e perfis de imagem medidos no fluxo transmitido. |
| M6 — Face 2D protegida | Não iniciado (0/8) | Efeitos alinhados e fallback sem quadro cru comprovado no OBS. |
| M7 — IA opcional | Não iniciado (0/6) | Segmentação local licenciada, medida e desligável. |
| M8 — Efeitos 3D/avatar | Não iniciado (0/8) | Importação e renderização 3D validadas com proteção contra falha. |
| M9 — Controles S600L | Em andamento (0/7) | UVC/HID documentados e controlados exclusivamente pelo PC. |
| M10 — Validação física | Em andamento (0/8) | Metas de qualidade, duração, latência, temperatura e estabilidade medidas. |
| M11 — Produto e publicação | Não iniciado (0/7) | Instalação limpa, inventário/licenças, documentação e release reproduzível. |

O trabalho deve seguir M1 antes de fixar a arquitetura do agente em M2. M2 e M3 podem então avançar em paralelo; M4 depende das duas pontas. M5–M8 são camadas de processamento e só entram depois do caminho de vídeo estável. M9–M10 dependem da S600L. M11 fecha a distribuição após os critérios aplicáveis. Os checkboxes por ID abaixo são a fonte oficial do progresso; uma etapa sem evidência continua aberta.

## Regras de acompanhamento

1. `[ ]` pendente; `[x]` concluído com evidência. Código escrito, sozinho, não conclui uma tarefa que pede validação.
2. Ao concluir um item, acrescente em `docs/TEST_RESULTS.md`: ID, commit/APK, equipamento e versões, procedimento, valores observados e link para log/artefato. Registre também falhas e retestes.
3. Uma fase termina quando todos os seus critérios de saída estão atendidos. Revise o checklist, faça commit e envie ao GitHub a cada fase concluída com sucesso.
4. Não declarar suporte a um modo, controle, efeito ou acelerador sem medição no hardware correspondente. Diferencie captura nativa de upscale.
5. Imagens, áudio, landmarks e métricas permanecem locais. Não adicionar upload, serviço em nuvem, root, bootloader, firmware ou comandos proprietários desconhecidos.
6. Não marcar dependências de hardware como concluídas usando mocks. Mock valida o software; validação física continua separada.
7. Para atualizar o total, contar somente as 87 caixas com IDs em “Marcos e checklist”. Uma caixa muda para `[x]` apenas depois de registrar em `TEST_RESULTS.md` o critério cumprido e a evidência observável; build, instalação, socket aberto ou teste loopback não substituem o fluxo ponta a ponta.
8. Ao fechar cada marco, revisar suas caixas e contagem, fazer commit e push do plano e das evidências junto com o código validado.

## Marcos e checklist

### M0 — Requisitos e arquitetura

- [x] **ARCH-01** Fixar o fluxo: S600L → USB do PC → agente Windows → rede local → REDMAGIC para processamento → rede local → PC/OBS. A webcam nunca se conecta ao telefone.
- [x] **ARCH-02** Revisar as 14 páginas do PDF V3 e preservar requisitos úteis: modo sem IA, perfis, GPU, segmentação, efeitos faciais, controles, sincronismo, medição e entrega.
- [x] **ARCH-03** Reconciliar os pontos incompatíveis do PDF: remover USB Host/UVC/HID do Android e mover captura, UVC/HID/UAC para o PC. Câmera interna do telefone não é fonte do produto.
- [ ] **ARCH-04** Aprovar tecnicamente o transporte com a prova de conceito M1; registrar versões, licenças, topologia, portas e configuração de firewall em `docs/ARCHITECTURE.md`.
- [ ] **ARCH-05** Fixar requisitos funcionais do primeiro MVP: iniciar/parar, seleção da câmera no PC, telefone conectado, vídeo de retorno no OBS, modo bypass e métricas visíveis.

**Saída de M0:** escopo e fluxo de dados documentados; seleção de transporte pendente da prova M1.

### M1 — Prova de transporte e risco técnico

- [x] **SPIKE-01** Gerar no PC uma cena sintética reproduzível (contador de quadros, áudio de referência, movimento e padrão de teste) sem webcam física. Evidência: `tools/synthetic_srt_source.ps1` e `docs/TEST_RESULTS.md`.
- [ ] **SPIKE-02** Comparar WebRTC para PC → Android com SRT/MPEG-TS recebido no Android. Medir decodificação em Surface/texture, cópias, latência, reconexão, uso de CPU e estabilidade.
- [x] **SPIKE-03** No Android, receber os quadros sintéticos, aplicar um shader de identidade e codificar H.264 por hardware. Evidência: round-trip SRT paisagem/retrato até FFmpeg no PC; `MediaMetrics` identificou `c2.qti.avc.encoder`, `hardware=1`; [TEST_RESULTS.md](TEST_RESULTS.md).
- [ ] **SPIKE-04** Enviar o vídeo processado ao OBS no PC; verificar a fonte em cena, timestamps, resolução, FPS e recuperação após queda de rede.
- [ ] **SPIKE-05** Comparar SRT e uma alternativa WebRTC/RTMP para Android → PC/OBS. Avaliar StreamPack como emissor SRT/TS com fonte Surface processada; confirmar compatibilidade no build e no aparelho. Não assumir que RootEncoder recebe SRT: o mantenedor confirma suporte apenas a envio, enquanto recepção exige outro componente.
- [ ] **SPIKE-06** Validar áudio de referência e escolher uma destas rotas: áudio UAC do PC transportado pelo telefone ou áudio mantido no PC/OBS com compensação medida.
- [ ] **SPIKE-07** Escolher e fixar dependências por versão e licença. Guardar um relatório curto com resultado, limitações e decisão, incluindo uma alternativa caso a rota escolhida falhe.

**Saída de M1:** um fluxo de vídeo sintético percorre PC → telefone → OBS, com plano de áudio e reconexão demonstrados. Se não atingir a meta, documentar a causa e trocar o transporte antes de avançar.

### M2 — Agente Windows e captura da webcam

- [x] **WIN-01** Definir o formato do agente Windows (serviço/CLI e interface local) e como ele inicia, para e expõe estado sem exigir conta ou nuvem. Evidência: CLI PowerShell com modos `doctor/devices/formats/synthetic/camera`, estado no terminal e encerramento por `Ctrl+C` ou duração limitada; [TEST_RESULTS.md](TEST_RESULTS.md).
- [x] **WIN-02** Enumerar dispositivos UVC no Windows com identificadores estáveis; permitir selecionar a S600L sem publicar número de série. A enumeração física repetiu o mesmo ID hasheado e o modo foi selecionado por esse ID. Evidência: [resultados de teste](TEST_RESULTS.md) e [sondagem física](evidence/s600l_pc_capture_probe_2026-12-06.md).
- [x] **WIN-03** Enumerar formatos, resoluções e FPS anunciados e distinguir modo pedido do modo realmente negociado. Foram anunciados modos MJPEG/YUY2 e negociados 720p30, 1080p30 e 1080p60. Evidência: [resultados de teste](TEST_RESULTS.md) e [sondagem física](evidence/s600l_pc_capture_probe_2026-12-06.md).
- [ ] **WIN-04** Capturar vídeo via API Windows validada (Media Foundation/Source Reader ou backend escolhido na M1), com timestamps monotônicos e encerramento/liberação corretos.
- [ ] **WIN-05** Receber e decodificar MJPEG quando necessário; preservar as amostras originais em testes locais e validar matriz/faixa de cor.
- [x] **WIN-06** Implementar fonte sintética no mesmo contrato da webcam para desenvolvimento e regressão. Evidência: MPEG-TS/H.264 por SRT e decodificação loopback local; [TEST_RESULTS.md](TEST_RESULTS.md).
- [ ] **WIN-07** Capturar áudio UAC via Windows quando anunciado; registrar timestamp, taxa, canais e dispositivo selecionado.
- [ ] **WIN-08** Tratar desconexão, troca de modo, câmera ocupada, falha de permissão e reconexão sem travar ou reter o dispositivo.
- [ ] **WIN-09** Criar interface local para câmera, resolução/FPS, endereço do telefone, conexão, iniciar/parar, áudio, logs e diagnósticos.

**Saída de M2:** câmera ou fonte sintética estável no agente; detalhes do modo negociado e timestamps disponíveis.

### M3 — Aplicativo Android como processador remoto

- [x] **AND-01** Remover Camera2, permissão `CAMERA` e inicialização da câmera interna. O telefone não captura a webcam nem abre sua própria câmera no fluxo normal. Evidência: build `assembleDebug`, instalação no NX809J e manifesto mesclado sem permissão/requisito de câmera; [TEST_RESULTS.md](TEST_RESULTS.md).
- [ ] **AND-02** Implementar tela de conexão com o agente do PC, estado de transporte, resolução/FPS, início/parada e erro recuperável.
- [ ] **AND-03** Implementar receiver do protocolo escolhido na M1 e decodificar com MediaCodec acelerado quando compatível.
- [ ] **AND-04** Definir `Frame` com timestamp monotônico, formato, matriz/faixa de cor, orientação, dimensão e propriedade de liberação.
- [ ] **AND-05** Manter filas limitadas a 2–3 quadros, descartar quadros vencidos e medir perdas/atrasos por etapa.
- [ ] **AND-06** Implementar cadeia `FrameSource → FrameProcessor → StreamSink`, usando entrada de rede e saída codificada de rede; fornecer `BypassProcessor` idempotente.
- [ ] **AND-07** Compor na GPU (OpenGL ES/EGL no primeiro perfil), com opção de bypass e uma textura de saída que alimenta o encoder.
- [ ] **AND-08** Codificar H.264 por hardware e encaminhar vídeo processado ao PC/OBS pelo protocolo decidido. Reportar codec real, resolução, bitrate e timestamps.
- [ ] **AND-09** Implementar ciclo de vida de rede e codec: pausa, saída, tela apagada, troca de rede, telefone desconectado, reconexão e liberação de recursos.
- [ ] **AND-10** Adicionar diagnóstico local por sessão: FPS, p50/p95/p99 por estágio, descartes, resolução, bitrate, memória, temperatura e estado CPU/GPU/NPU quando disponível.

**Saída de M3:** build ARM64 conecta ao agente, processa quadros recebidos, retorna vídeo e não pede acesso à câmera do telefone.

### M4 — Integração com OBS e áudio

- [ ] **OBS-01** Documentar e automatizar a configuração de entrada do OBS; preferir SRT/MPEG-TS se confirmado na M1. Quando aplicável, usar Media Source em modo listener.
- [ ] **OBS-02** Validar vídeo retornado no OBS a 1080p30 com fonte sintética, overlay/contador visível e nenhuma captura direta da câmera pelo Android.
- [ ] **OBS-03** Selecionar uma única rota de áudio, documentar relógio, amostragem, canais e atraso configurável.
- [ ] **OBS-04** Medir desvio A/V no início e fim de sessão e manter ≤50 ms no perfil MVP.
- [ ] **OBS-05** Testar start/stop, perda de Wi-Fi, mudança de endereço, receptor reiniciado e retomada sem congelamento permanente.
- [ ] **OBS-06** Validar firewall local e limitar a comunicação às portas/protocolos documentados; mostrar endereço e estado para ajudar diagnóstico.

**Saída de M4:** vídeo e áudio utilizáveis no OBS e retomada documentada em rede local.

### M5 — Aprimoramento clássico de imagem e perfis

- [ ] **IMG-01** Criar perfis Original (bypass), Natural, Pouca luz, Estúdio e Manual, com troca sem reiniciar a conexão.
- [ ] **IMG-02** Implementar correção de cor, contraste, curva tonal, LUT e nitidez moderada na GPU; comparar A/B com bypass.
- [ ] **IMG-03** Implementar denoise/deblocking conservador; rejeitar histórico temporal quando houver movimento e medir ghosting/flicker.
- [ ] **IMG-04** Medir histograma, clipping, ruído em áreas estáticas, movimento e nitidez; exibir indisponibilidade de qualquer métrica.
- [ ] **IMG-05** Validar cor, faixa, proporção, crop, rotação e espelhamento com padrões sintéticos e carta de cores.
- [ ] **IMG-06** Implementar adaptação térmica observável: desligar primeiro processamento caro e IA opcional, depois reduzir FPS/resolução conforme perfil; nunca sobrepor proteções térmicas do Android.

**Saída de M5:** filtros convencionais e modo bypass funcionam no caminho transmitido, com estado comparável e métricas.

### M6 — Rastreamento facial e efeitos 2D protegidos

- [ ] **FACE-01** Auditar MediaPipe Face Landmarker, versões, modelo, licença e custo no REDMAGIC antes de incluir no APK.
- [ ] **FACE-02** Executar rastreamento assíncrono em resolução reduzida e sincronizar resultados ao timestamp; corrigir crop, rotação, escala e espelhamento.
- [ ] **FACE-03** Importar PNG/WebP local validado e ancorar máscara 2D a landmarks com escala, rotação, deslocamento e opacidade configuráveis.
- [ ] **FACE-04** Implementar recortes dos contornos reais dos olhos e lábios, independentes, com margem e suavização.
- [ ] **FACE-05** Implementar seleção/cobertura de múltiplos rostos e presets versionados para asset, recortes, fundo e qualidade.
- [ ] **FACE-06** No modo protegido, produzir somente composição segura. Se rastreamento falhar, ficar vencido, perder rosto ou codec/modelo falhar, cobrir tudo com fallback opaco ou tela neutra; nunca retornar vídeo cru.
- [ ] **FACE-07** Inspecionar saída OBS quadro a quadro com fala, piscadas, óculos, barba, pouca luz, rotação, oclusão e múltiplos rostos; exigir zero quadros crus durante falhas provocadas.
- [ ] **FACE-08** Informar que a máscara visual não anonimiza voz, corpo, cenário nem outras características identificáveis.

**Saída de M6:** máscara 2D ao vivo e proteção contra falha comprovada na saída que chega ao OBS.

### M7 — Segmentação e IA opcional

- [ ] **AI-01** Manter o aplicativo funcional sem IA/modelo/rede; bypass e filtros clássicos continuam disponíveis.
- [ ] **AI-02** Auditar modelo pré-treinado, peso, licença, hash, runtime e redistribuição antes de empacotar.
- [ ] **AI-03** Implementar segmentação local reduzida e refinamento na GPU; oferecer remover, desfocar e substituir fundo.
- [ ] **AI-04** Comparar CPU/GPU e QNN/QAIRT somente se o backend puder ser executado e medido neste dispositivo; não inferir uso da NPU pelo nome do SoC.
- [ ] **AI-05** Testar cabelo, movimento, baixa luz, bordas, temperatura e custo de cópia; manter o recurso opcional e desligável.
- [ ] **AI-06** Avaliar upscale convencional e IA, 4K nativo e ampliado separadamente. Manter super-resolução experimental desligada por padrão até apresentar benefício mensurado.

**Saída de M7:** IA opcional local, licenciada e medida, com modo sem IA sempre operacional.

### M8 — Efeitos faciais 3D e avatar

- [ ] **FX3D-01** Auditar renderer (Filament ou OpenGL ES existente), suporte GLB/glTF, dependências, licenças, limites de textura/geometria e custo térmico.
- [ ] **FX3D-02** Implementar importação local validada de GLB, materiais e texturas; limitar tamanho/complexidade, tratar erro e manter os assets no dispositivo.
- [ ] **FX3D-03** Ancorar pose 3D aos landmarks e à matriz facial; calibrar escala, crop, rotação, espelhamento e profundidade estimada sem tratá-la como medida física.
- [ ] **FX3D-04** Renderizar máscara/objeto 3D e avatar completo da cabeça; suportar expressão/blendshapes somente quando o asset e backend fornecerem esses dados.
- [ ] **FX3D-05** Expor olhos e boca reais de forma independente, recortados por contornos rastreados, com margem, suavização e fallback protegido.
- [ ] **FX3D-06** Integrar troca de efeitos, assets, fundo e perfis sem interromper o fluxo; em múltiplos rostos, permitir cobrir todos ou bloquear a saída até selecionar o alvo.
- [ ] **FX3D-07** Aplicar a política fail-closed a todos os efeitos 2D/3D: rastreamento ausente, vencido ou inválido nunca libera quadro cru.
- [ ] **FX3D-08** Validar fala, piscadas, óculos, barba, oclusão, rotação, pouca luz e múltiplas pessoas; inspecionar quadro a quadro a saída efetivamente recebida pelo OBS.

**Saída de M8:** modos 3D/ avatar funcionam no vídeo enviado ao OBS e mantêm a proteção durante falhas de rastreamento.

### M9 — Controles da S600L no PC

- [ ] **CTRL-01** Com a S600L conectada ao PC, registrar VID/PID, revisão, velocidade USB, interfaces UVC/HID/UAC, endpoints, modos e controles; mascarar serial.
- [ ] **CTRL-02** Consultar suporte/faixas/defaults de controles UVC antes de exibi-los; não assumir unidades nem controles disponíveis.
- [ ] **CTRL-03** Implementar somente controles suportados e autorizados: exposição, ganho, foco, zoom, brilho, contraste, saturação, matiz, gamma, nitidez, balanço de branco, anticintilação e contraluz.
- [ ] **CTRL-04** Serializar comandos no PC, respeitar faixa/passo/timeout, confirmar com leitura e salvar/restaurar somente valores iniciais conhecidos.
- [ ] **CTRL-05** Auditar relatório HID da luz S600L a partir de fonte verificável e validar VID/PID, interface, report ID e tamanho. Não varrer comandos. Falha de HID não pode parar vídeo.
- [ ] **CTRL-06** Implementar ajuste automático opcional e lento (intervalos iniciais 0,5–2 s), com histerese, trava manual e fallback que mantém a transmissão.
- [ ] **CTRL-07** Validar perfis Original, Natural, Pouca luz, Estúdio e Manual na câmera real e registrar controles ausentes.

**Saída de M9:** controles e luz funcionam pelo PC em escopo documentado, sem firmware alterado.

### M10 — Validação física e metas de desempenho

- [ ] **HW-01** Com a S600L disponível, validar cabo, USB host do PC, descritores e estabilidade; a webcam continua conectada somente ao PC.
- [ ] **HW-02** Medir modos realmente negociados, incluindo 1080p30/60 MJPEG e 4K30 quando anunciados; registrar YUY2 e limite de largura de banda.
- [ ] **HW-03** Validar webcam direta no PC como baseline e comparar com telefone em bypass, filtros e IA usando a mesma cena, luz, enquadramento e bitrate.
- [ ] **HW-04** Executar MVP 1080p30 por 30 min: ≥29,7 FPS sustentados, perdas ≤1%, latência ponta a ponta p95 ≤250 ms e desvio A/V ≤50 ms.
- [ ] **HW-05** Executar perfil 1080p60 por 60 min: ≥59,4 FPS, perdas ≤1%, p95 ≤150 ms em LAN cabeada e desvio A/V ≤50 ms.
- [ ] **HW-06** Avaliar 4K30 nativo apenas se negociado e sustentável; medir temperatura e codec. Identificar explicitamente upscale de 1080p.
- [ ] **HW-07** Executar duração com filtros, segmentação e efeitos ativos; registrar FPS, latência, picos térmicos, memória, falhas e retomada.
- [ ] **HW-08** Se S600L estiver indisponível, manter HW-01–08 pendentes e publicar apenas os resultados sintéticos/telefone, identificados como tais.

**Saída de M10:** metas físicas e de desempenho foram medidas com a webcam ligada somente ao PC. Se a câmera ficar indisponível em uma etapa futura, mantenha os itens afetados pendentes e identifique os resultados publicados como sintéticos/telefone.

### M11 — Produto, documentação e publicação

- [ ] **REL-01** Remover código morto Camera2/UVC-Android, permissões e dependências que não fazem parte da arquitetura final.
- [ ] **REL-02** Preparar distribuição do agente Windows e do APK ARM64, configuração inicial, logs e instruções de rede local.
- [ ] **REL-03** Fixar dependências, registrar licenças e hashes dos modelos; gerar inventário de componentes e limitações conhecidas.
- [ ] **REL-04** Documentar instalação em ordem: agente PC, webcam no PC, OBS, telefone na mesma rede, emparelhamento local, iniciar fluxo.
- [ ] **REL-05** Fazer uma compilação limpa e validar instalação, atualização, remoção, conexão, uso offline de internet e desinstalação.
- [ ] **REL-06** Publicar código, releases e relatórios sem rostos, áudios, serial, IP público, credenciais ou dados privados.
- [ ] **REL-07** Conferir que os critérios M0–M10 e limitações de hardware estejam refletidos no README antes de declarar o aplicativo completo.

**Definição de concluído do produto:** o fluxo de software PC → Android → PC/OBS, integração OBS/áudio, processamento e modos de proteção oferecidos passam por M1–M8 e M11. O suporte declarado à EMEET S600L e a conclusão física do projeto também exigem M9–M10 quando a câmera estiver disponível. Até lá, publicar separadamente o que foi demonstrado sinteticamente, no telefone e no hardware físico.

## Protocolo de medição

- Anotar commit, versão do agente/APK, PC, Windows, telefone/Android, OBS, transporte, resolução/FPS negociados, codec, bitrate, rede e duração.
- Registrar quadros recebidos no PC, enviados ao telefone, processados, codificados e recebidos no OBS. Informar denominador e janela de perda.
- Usar timestamp monotônico por quadro e marcador visual para medir p50/p95/p99 e latência ponta a ponta. Não usar o intervalo entre quadros como substituto da latência.
- Medir sincronismo com evento audiovisual simultâneo no começo e no fim do ensaio.
- Para modo protegido, provocar falha e inspecionar quadro a quadro a saída observada no OBS. Guardar apenas material de teste autorizado.

## Referências técnicas

- [PDF de especificação V3](C:/Users/adria/Downloads/projeto_snapdragon_webcam_obs_v3.pdf)
- [Windows: captura de áudio/vídeo com Media Foundation](https://learn.microsoft.com/en-us/windows/win32/medfound/audio-video-capture-in-media-foundation)
- [Android: API MediaCodec](https://developer.android.com/reference/android/media/MediaCodec)
- [OBS: guia de SRT](https://obsproject.com/kb/srt-protocol-streaming-guide)
- [RootEncoder: código SRT](https://github.com/pedroSG94/RootEncoder/blob/master/library/src/main/java/com/pedro/library/srt/SrtStream.kt)
- [RootEncoder: discussão sobre recepção SRT no Android](https://github.com/pedroSG94/RootEncoder/discussions/1979)

## Controle de gamma EGL — 2026-12-06

- **Implementação** — Android 0.10.0 (`versionCode=28`) adiciona gamma de 0,50 a 2,00 ao controle Manual. O shader aplica `pow(clamp(color), 1/gamma)` após brilho, contraste e saturação; gamma 1,00 é neutro, e Pouca luz inicia em 1,15. Original permanece em bypass. Prévia e encoder usam o mesmo shader.
- **Build/instalação** — `:app:assembleDebug` passou; `adb install -r -d` retornou `Success`; o NX809J confirmou `versionName=0.10.0`, `versionCode=28`. APK SHA-256 `4B627DFB6B981844A08304F47D087091BD0D92A8E08B7E41632B3CC872A2D9E3`.
- **Validação pendente** — A tela estava bloqueada (`mDreamingLockscreen=true`). Não foi iniciada sessão nem inspecionada a imagem. A calibração visual, comparação A/B e custo GPU/térmico ainda precisam de medição com o telefone desbloqueado. A câmera externa continua no PC; o APK não pede acesso à câmera Android.
- **Progresso** — Nenhuma caixa marcada; total **10/87**. `IMG-01` e `IMG-02` seguem abertos.

## Descoberta local do agente PC — 2026-12-06

- **Implementação** — O PC anuncia, uma vez por segundo, um beacon próprio UDP multicast `239.255.42.99:39710` ao operar em `synthetic`/`camera` no modo listener. O Android recebe anúncios apenas em primeiro plano, valida origem RFC1918 e campos, expira peers após 5 s e lista endpoints. Um único agente preenche os campos vazios; múltiplos agentes podem ser selecionados. Nenhum fluxo SRT começa sem o botão Conectar. `-DisableDiscovery` desliga o anúncio.
- **Dados e limites** — O anúncio não inclui IP (o telefone usa a origem do datagrama), hostname, serial ou credenciais. Multicast pode ser bloqueado por isolamento de clientes, VPN ou política do Wi‑Fi; o endpoint manual continua disponível. A descoberta não mede nem melhora latência/jitter do streaming. Com target 35 o acesso local é permitido via `INTERNET`; target 37 exigirá permissão de rede local segundo a política Android.
- **Build/instalação** — Android 0.10.1 (`versionCode=29`) compilou; o agente passou pelo parser PowerShell. Um primeiro APK 0.10.1, SHA-256 `745880A591BDE69D5F7B45023761C61F5EB5924287CADB81913AA35F28403BE7`, foi instalado. A substituição pelo APK candidato final, SHA-256 `7929D66D056E83D63F8438B42575DDA9B291EC8B7E27CBC94E55756934FDEA97`, foi recusada pelo Package Manager por falta de espaço interno; `df` mostrou 613 MiB livres, mas o instalador exigiu mais. O pacote instalado ainda informa versão 0.10.1/code 29.
- **Validação pendente** — O telefone estava bloqueado (`mDreamingLockscreen=true`), então não houve recepção real do beacon nem conexão SRT. Não apagamos dados nem cache do telefone. Nenhuma caixa foi marcada; total **10/87**.
