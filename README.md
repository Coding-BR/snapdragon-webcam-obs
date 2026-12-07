# Snapdragon Webcam Lab

Projeto para usar a EMEET S600L ligada por USB ao PC, enviar o vídeo ao REDMAGIC 11 Pro para processamento local e retornar a saída ao PC/OBS. A webcam não será conectada ao smartphone.

## Estado

O plano oficial com 87 tarefas marcáveis está em [docs/PROJECT_PLAN.md](docs/PROJECT_PLAN.md); a arquitetura está em [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). **10/87 tarefas** têm evidência suficiente para serem marcadas como concluídas.

Três modelos faciais TFLite oficiais, com hashes e licença Apache 2.0, estão fixados em `models/face_landmarker_float16_1`; `tools/fetch_face_landmarker_models.ps1` reproduz e valida a extração. A build debug 0.10.8 introduziu os pesos e LiteRT apenas para uma sonda sintética; no NX809J, tensores zero executaram no CPU e o delegate GPU foi considerado incompatível. O app ainda não usa os modelos para processar vídeo. O APK release continua sem esses assets/dependências. Veja a [auditoria](docs/evidence/offline_face_models_runtime_audit_2026-12-06.md) e a [sonda debug](docs/evidence/offline_face_models_runtime_probe_2026-12-06.md).

O build debug atual é **0.10.11** (`versionCode=39`) e foi instalado no NX809J sem apagar dados. A sonda sintética LiteRT executou os três modelos no CPU; o delegate GPU foi marcado incompatível. O app ainda não usa esses modelos para processar vídeo, e a retenção de tela da versão 0.10.7 não foi revalidada nesta build. A 0.10.6 registra latência SRT pedida e negociada e TSBPD; os harnesses exportam esses campos nos CSVs de correlação e amostras SRT. A mídia trafega pela LAN/Wi‑Fi entre PC e telefone; o cabo USB fica para ADB/manutenção. LocalSend inspira a descoberta multicast, enquanto a transferência HTTP(S) de arquivos não substitui o fluxo contínuo SRT. A validação multicast ponta a ponta ainda está pendente. `assembleRelease` gera APK não assinado; assinatura de distribuição não configurada. O último round-trip físico S600L documentado (0.10.4, webcam somente no PC) mediu idade pós-DirectShow p50/p95 **295,6/445,3 ms**, primeira imagem em 7,9 s. A meta p95 ≤250 ms continua aberta; consulte [evidência da sonda facial](docs/evidence/offline_face_models_runtime_probe_2026-12-06.md), [sessão visível](docs/evidence/android_visible_session_0.10.7_2026-12-06.md), [latência física](docs/evidence/s600l_android_0.10.4_physical_latency_2026-12-06.md), [descoberta](docs/evidence/pc_discovery_android_interface_0.10.5_2026-12-06.md) e [telemetria SRT](docs/evidence/srt_negotiated_latency_2026-12-06.md).

A rodada mais recente no NX809J (0.10.11) mediu, com fonte sintética 1080p30/8 Mb/s e SRT de 30 ms por perna, idade p50/p95 de **340,0/409,0 ms**. A atribuição por callback foi origem→player **201,3/265,2 ms** e callback→PC **136,2/151,5 ms**. Em 133 callbacks com snapshots de até 1,5 s, buffer total p50/p95 **148/253 ms** e LoadControl **115/118 ms**; na janela de maior atraso, buffer e etapa de entrada cresceram juntos, sem prova de causalidade. A rede não perdeu quadros. Meta p95 ≤250 ms aberta; veja a [medição de buffer por callback](docs/evidence/player_buffer_callback_correlation_0.10.11_2026-12-06.md). Nenhuma webcam, áudio ou mídia gravada foi usada nesta medição.

Uma rodada sintética anterior mediu 720p30 e 1080p30 por SRT/Wi‑Fi, inclusive entrada de 8,61 Mb/s, sem perdas e com RTT p95 próximo de 11 ms. A idade p95 ainda ficou em 314,9–399,0 ms; o buffer do player p95 chegou a 473 ms. Isso não mediu o máximo do Wi‑Fi nem o caminho físico da webcam; veja [comparação SRT sintética](docs/evidence/srt_wifi_synthetic_load_0.10.8_2026-12-06.md).

A versão 0.10.3 acrescenta percentis de variação de cadência depois da decodificação. O agente PC agora resume também RTT, filas e contadores SRT de entrada e saída. Em Wi‑Fi 5 GHz, dois ensaios físicos de 30 s deram idade pós-DirectShow p50/p95 de **306,8/424,2 ms** e **310,3/625,2 ms**; o sintético de 30 s deu **310,5/329,6 ms**. Não houve perdas/retransmissões SRT; o segundo ensaio físico teve picos de RTT/fila e buffer do player junto dos picos de idade. A meta p95 ≤250 ms segue aberta. Variação de RTT do SRT não é jitter de pacotes, e a variação da idade inclui o pipeline inteiro. O fluxo contínuo permanece SRT; o beacon multicast do projeto trata somente da descoberta PC↔Android, com LocalSend como referência para essa etapa. Veja [medição e interpretação](docs/evidence/srt_latency_jitter_nx809j_0.10.3_2026-12-06.md).

No Windows, o FFmpeg/DirectShow enumera `Microfone (EMEET SmartCam S600L)` com formatos PCM anunciados de 8 a 96 kHz; o fluxo de áudio não foi aberto. Sincronismo e a escolha entre manter o áudio no PC/OBS ou transportá-lo pelo telefone continuam pendentes. Veja [enumeração e limites](docs/evidence/s600l_audio_endpoint_enumeration_2026-12-06.md).

A versão 0.10.4 inclui entrada RTSP/H.264 experimental e diagnóstico da cadeia de causas do player. Em duas medições sintéticas RTSP/RTP sobre TCP, p50/p95 foram **296,9/368,9 ms** e **295,2/371,3 ms**, com buffer p95 do player Android de 630/643 ms. As duas execuções SRT estáveis comparáveis tiveram p95 de **324,5/330,9 ms** e buffers p95 de 440/342 ms; uma terceira execução SRT apresentou pico de 447,8 ms e foi mantida como resultado, sem ser descartada. RTSP não melhorou a cauda nem o buffer e continua opcional; SRT segue padrão. O teste RTSP usa MediaMTX e uma normalização de SDP somente no harness, pois a linha de nome de sessão emitida pelo servidor foi rejeitada pelo parser Media3. Nenhuma mídia foi salva. Veja [comparação experimental](docs/evidence/rtsp_media3_input_comparison_0.10.4_2026-12-06.md).

A S600L completou round-trip físico PC → NX809J → OBS em 720p30 nas versões 0.9.6/0.9.7, com rotação correta em 0°. Os resultados de 0.9.7 (p50/p95 **297/328 ms**, primeira imagem em 6,6 s) são históricos; a leitura mais recente do 0.10.3 está na evidência SRT acima. Áudio sincronizado, meta de p95 ≤250 ms e estabilidade longa continuam pendentes. Veja [latência física 0.9.7](docs/evidence/s600l_android_0.9.7_physical_latency_2026-12-06.md), [latência sintética histórica](docs/evidence/synthetic_latency_profile_comparison_2026-12-06.md), [round-trip OBS](docs/evidence/s600l_android_0.9.7_physical_roundtrip_2026-12-06.md), [orientação](docs/evidence/s600l_android_0.9.6_orientation_fix_2026-12-06.md) e [resultados de teste](docs/TEST_RESULTS.md).

No PC atual, um ensaio local de captura/codificação S600L 1080p60 comparou x264, AMD AMF e Media Foundation, descartando a saída. AMF processou 60 FPS com menos CPU e memória que x264. Também passou um loopback SRT sintético PC→PC, que decodificou 298/299 quadros. Isso não prova menor latência, qualidade visual equivalente nem o caminho Android/OBS; o agente mantém `auto`/x264 como padrão até essa comparação. Veja [medição dos encoders](docs/evidence/s600l_encoder_benchmark_2026-12-06.md).

Há uma prova isolada da ponte SRT→MediaMTX→WHEP em [tools/mediamtx_whep_spike.ps1](tools/mediamtx_whep_spike.ps1). Execute `.\tools\mediamtx_whep_spike.ps1 -RunDurationSeconds 60`; o script baixa MediaMTX v1.22.1, verifica o SHA-256 e publica uma fonte sintética em loopback. Com `-PcAddress <IPv4 privado do PC>`, o endpoint WHEP fica acessível na LAN; a S600L continua ligada somente ao PC e pode ser selecionada com `-CameraDeviceId`. A prova confirmou o recebimento WebRTC no navegador do PC, mas não no Android; o app ainda não tem entrada WHEP integrada e não há medição de latência nessa rota. Veja [resultados e limites](docs/evidence/webrtc_transport_spike_2026-12-06.md).

O status rastreável permanece **10/87 tarefas concluídas**. Siga a ordem e marque cada critério somente com evidência no [plano oficial](docs/PROJECT_PLAN.md); consulte os [resultados de teste](docs/TEST_RESULTS.md).

## Arquitetura-alvo

1. Conectar a webcam por USB ao computador.
2. O agente Windows captura e envia vídeo e áudio pela rede local.
3. O Android recebe os quadros, processa-os no telefone e envia o resultado ao PC.
4. O OBS recebe a imagem processada no PC.

O plano inclui modo sem IA, filtros GPU, perfis, efeitos faciais, proteção contra falhas, áudio sincronizado, diagnósticos, controles UVC/HID no PC e validação por fases. Veja os critérios e o status por tarefa no plano.

## Histórico do protótipo antigo

O protótipo Camera2 foi removido em `AND-01`. O APK não pede a permissão `CAMERA`; contém uma tela de conexão e um receptor SRT experimental. Handshake, decodificação, composição EGL e retorno H.264 foram exercitados com fontes sintéticas. A S600L também percorreu o caminho físico PC → telefone → OBS em 720p30; uma interrupção controlada da fonte foi seguida por retomada do player e novos quadros no OBS. A latência física pós-DirectShow foi medida em p50/p95 297/328 ms; o tempo até a primeira imagem foi 6,6 s. Exposição do sensor, áudio sincronizado e duração prolongada continuam pendentes.

## Construção

O app pode ser compilado com JDK 17+ e Android SDK 37. O build usa Gradle 9.4.1, AGP 9.2.1 e Kotlin 2.4.10. O APK de depuração é direcionado a `arm64-v8a`, a arquitetura do NX809J:

```powershell
.\gradlew.bat assembleDebug
```

O build valida compilação, dependências e manifesto sem permissão de câmera. O round-trip físico confirma vídeo pela S600L, pelo NX809J e até uma fonte OBS, incluindo recuperação após interrupção; a estimativa de 156 ms veio de fonte sintética e não mede o sensor/captura física, o sincronismo A/V nem a operação prolongada. As instruções de instalação e configuração do produto serão finalizadas em `REL-04`.

A sonda temporária de runtime facial é acionada manualmente por `tools/probe_face_models.ps1`. Ela executa tensores zero nos três modelos, compara CPU com a rota que anexa o delegate GPU e grava o relatório no armazenamento privado do app. O delegate pode deixar operadores não suportados na CPU; o relatório não prova offload integral. A sonda não usa a webcam, não envia dados pela rede e não prova precisão/detecção facial. Os pesos e LiteRT são adicionados somente à build debug.

No APK debug, os eventos de conexão SRT, estado do Media3, resolução e quadros EGL ficam somente no armazenamento privado do telefone. Leia-os pelo ADB com `adb shell run-as com.codingbr.snapdragonweblab cat files/srt_diagnostics.log`; não há envio automático desses dados.

## Agente local do Windows

O agente inicial é um CLI PowerShell que usa um FFmpeg instalado no PC. Não requer conta ou serviço em nuvem e não altera o Firewall. PC e REDMAGIC ficam na mesma rede. Para a entrada, o PC abre um listener SRT e o Android conecta como caller ao IP privado do PC; esse sentido evita manter um `accept()` nativo bloqueado no telefone durante reconexões:

```powershell
powershell.exe -NoProfile -File .\tools\pc_agent.ps1 -Mode doctor
powershell.exe -NoProfile -File .\tools\pc_agent.ps1 -Mode devices
powershell.exe -NoProfile -File .\tools\pc_agent.ps1 -Mode synthetic -TransportMode listener -BindAddress 'IP_PRIVADO_DO_PC' -Port 9998
```

No campo de entrada do app use `srt://IP_PRIVADO_DO_PC:9998?mode=caller`. Para uma câmera conectada por USB ao PC, use `-Mode camera -DeviceId 'cam-…'` com as mesmas opções `-TransportMode listener -BindAddress`; por padrão, `-CameraRotationDegrees 0` preserva a orientação da captura. Passe `-CameraRotationDegrees 180` se a câmera estiver montada de cabeça para baixo. A webcam não se conecta ao telefone.

Para o retorno, configure no OBS uma fonte **Media Source** como SRT listener em `srt://IP_PRIVADO_DO_PC:9999?mode=listener&latency=30000&payload_size=1316&transtype=live&messageapi=1`. No campo de retorno do app, use o mesmo IP e a porta `9999` com `mode=caller`. A porta de retorno é separada da entrada `9998`.

O agente foi verificado no Windows PowerShell 5.1, incluído no Windows, e no PowerShell 7.

O modo `synthetic` gera um padrão de teste 1280×720/30 com H.264 por MPEG-TS/SRT. Pare com `Ctrl+C` ou limite o ensaio com `-RunDurationSeconds 10`. `-Mode devices` mostra nomes e IDs locais calculados por hash do moniker, sem exibir o identificador bruto. Consulte formatos com `-Mode formats -DeviceId 'cam-…'`; inicie a câmera com `-Mode camera -DeviceId 'cam-…' -TransportMode listener -BindAddress 'IP_PRIVADO_DO_PC'`. Também é possível selecionar pelo nome se ele for único. A S600L foi enumerada, capturada no PC e validada no caminho até o OBS; veja [captura local](docs/evidence/s600l_pc_capture_probe_2026-12-06.md), [rotação no PC](docs/evidence/s600l_rotation_pc_probe_2026-12-06.md) e [round-trip físico](docs/evidence/s600l_phone_obs_roundtrip_2026-12-06.md).

O FFmpeg precisa incluir o protocolo SRT e pelo menos um encoder H.264. `auto` mantém a seleção compatível existente, preferindo `libx264` e usando `h264_mf` como alternativa; `-VideoEncoder h264_amf` seleciona AMD AMF quando o build e o driver oferecem suporte. Exemplo: acrescente `-VideoEncoder h264_amf` ao comando de câmera. O modo `doctor` mostra o encoder selecionado; `devices` apenas enumera fontes. AMF ainda precisa de validação no round-trip Android/OBS antes de ser recomendado como padrão. O agente não inclui nem redistribui FFmpeg. Se o Firewall bloquear a rede, o script informa o limite e não cria regras automaticamente.

## Fonte sintética M1

Para gerar vídeo de teste sem conectar a webcam, execute `tools/synthetic_srt_source.ps1`. Ele cria um padrão de movimento com contador de quadros e áudio de tom, codifica H.264/AAC e abre um listener SRT local. O FFmpeg precisa ter SRT, `drawtext` e o encoder H.264 `libopenh264` ou `libx264`; o script escolhe o encoder disponível e usa parâmetros de baixa latência para `libx264`.

O modo padrão abre um listener no PC; no telefone use `srt://IPV4_PRIVADO_DO_PC:9998?mode=caller&latency=30000&payload_size=1316&transtype=live&messageapi=1`. O perfil padrão usa 30 ms; o parâmetro SRT `latency` da URL é em microssegundos (30 ms = 30000):

```powershell
# substitua pelo IPv4 privado da interface do PC que alcança o telefone
.\tools\synthetic_srt_source.ps1 -BindAddress 'IPV4_PRIVADO_DO_PC'
```

No APK **debug**, o MCP/ADB pode configurar as duas pernas sem tocar na interface. Inicie um listener de entrada PC com `pc_agent.ps1` e um listener de retorno no OBS/PC; então lance a atividade com os dois endereços locais:

```powershell
adb shell am start -n com.codingbr.snapdragonweblab/.MainActivity `
  -a com.codingbr.snapdragonweblab.DEBUG_CONNECT `
  --es debug_input_endpoint 'srt://IPV4_DO_PC:38627?mode=caller' `
  --es debug_output_endpoint 'srt://IPV4_DO_PC:38628?mode=caller'
```

O app abre a entrada PC → telefone e inicia automaticamente a saída quando recebe o primeiro quadro. Envie o padrão sintético para a porta 38627 e confira no receptor PC a saída da porta 38628. Essa ação é habilitada somente em build debug; não abre a webcam nem captura a tela do telefone.

Para repetir o fluxo sintético PC → NX809J → receptor FFmpeg no PC com o APK debug atual, use `tools/phone_synthetic_roundtrip.ps1 -PcAddress 'IPV4_PRIVADO_DO_PC' -TraceTimestamps`. Para medir a idade de quadros sem salvar mídia, use `tools/measure_synthetic_roundtrip_latency.ps1 -PcAddress 'IPV4_PRIVADO_DO_PC' -DurationSeconds 24`. Para a EMEET física, sempre ligada por USB somente ao PC, use `tools/measure_physical_camera_roundtrip.ps1 -PcAddress 'IPV4_PRIVADO_DO_PC' -DeviceId 'cam-…' -DurationSeconds 30`; o harness mede a idade dos quadros e descarta o recorte em memória. Exige o telefone desbloqueado e autorizado por ADB; durante a sessão, mantém a tela acordada somente enquanto carrega por USB e restaura essa configuração ao sair. Não captura a tela, não grava imagem/vídeo/áudio e não altera o Firewall. CSV e diagnósticos ficam numa pasta temporária local, incluindo `android_pc_clock_correlation.csv` para correlacionar buffer do player, estatísticas SRT e `frame_timing` com a idade dos quadros; a incerteza estimada aparece em cada linha.

Para repetir o ensaio integrado pelo OBS sem gravar, use `tools/obs_synthetic_roundtrip.ps1 -PcAddress 'IPV4_PRIVADO_DO_PC' -DurationSeconds 18`. O modo padrão usa fonte sintética; para webcam, informe `-CameraDeviceId 'cam-…' -CameraWidth 1280 -CameraHeight 720 -CameraFps 30`. O modo completo exige o NX809J desbloqueado, APK debug atual instalado, câmera conectada ao PC e OBS fechado. O harness cria uma cena temporária e consulta amostras em memória; não salva vídeo/áudio, não captura a tela do telefone e não altera regras do Firewall. A integração física no OBS foi confirmada no 0.9.7; uma amostra retornada mostrou a S600L em pé com rotação 0°. A interface do app ainda não foi inspecionada. Veja [latência física](docs/evidence/s600l_android_0.9.7_physical_latency_2026-12-06.md), [comparação sintética](docs/evidence/synthetic_latency_profile_comparison_2026-12-06.md), [S600L no telefone e OBS](docs/evidence/s600l_android_0.9.7_physical_roundtrip_2026-12-06.md) e [correção de rotação](docs/evidence/s600l_rotation_pc_probe_2026-12-06.md).

PC e telefone precisam estar na mesma rede local. O script não altera regras do firewall. Veja o progresso e as evidências em `docs/PROJECT_PLAN.md` e `docs/TEST_RESULTS.md`.

Para validar somente a descoberta multicast, sem iniciar FFmpeg nem abrir um listener SRT, use `tools/pc_discovery_probe.ps1 -PcAddress 'IPV4_PRIVADO_DO_PC' -DurationSeconds 8`. Com o NX809J desbloqueado e o app aberto, o probe envia anúncios sintéticos por 8 s; ele não transmite mídia e não altera o Firewall. A interface pode preencher um endpoint de teste sem listener, então não toque em **Conectar**.
