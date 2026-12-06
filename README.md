# Snapdragon Webcam Lab

Projeto para usar a EMEET S600L ligada por USB ao PC, enviar o vídeo ao REDMAGIC 11 Pro para processamento local e retornar a saída ao PC/OBS. A webcam não será conectada ao smartphone.

## Estado

O plano oficial com 87 tarefas marcáveis está em [docs/PROJECT_PLAN.md](docs/PROJECT_PLAN.md); a arquitetura está em [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). **10/87 tarefas** têm evidência suficiente para serem marcadas como concluídas.

O build debug **0.9.7** (`versionCode=25`, SHA-256 `AB781980B80C385A7D0FF72467633A51333C4CF0499563907AE9D6C925EF759E`) compilou, instalou e completou o round-trip físico no NX809J/API 36 e no OBS. A S600L fica no USB do PC; PC↔telefone já transporta vídeo por Wi‑Fi/SRT. A medição física mais recente, em 720p30, obteve p50/p95 **297/328 ms** depois de uma primeira imagem em **6,6 s**; a meta de p95 ≤250 ms não foi atingida. O telefone estava em Wi‑Fi 2,4 GHz/canal 11; a taxa máxima da rede não foi medida. A análise do LocalSend concluiu que seu protocolo HTTP(S) é para arquivos; a descoberta multicast pode ser avaliada separadamente, mas não substitui o streaming SRT. O perfil sintético a 30 ms deu p50/p95 **301/330 ms**; 25 ms não trouxe ganho consistente e 20 ms piorou. Três ajustes Android 0.9.8 de fila/catch-up foram descartados; 0.9.7 permanece a referência. Áudio sincronizado e estabilidade longa seguem pendentes. O plano continua em **10/87 tarefas**, sem caixas novas marcadas. Evidências: [latência física](docs/evidence/s600l_android_0.9.7_physical_latency_2026-12-06.md), [latência sintética](docs/evidence/synthetic_latency_profile_comparison_2026-12-06.md), [round-trip OBS](docs/evidence/s600l_android_0.9.7_physical_roundtrip_2026-12-06.md), [orientação](docs/evidence/s600l_android_0.9.6_orientation_fix_2026-12-06.md) e [plano](docs/PROJECT_PLAN.md).

O build de desenvolvimento **0.9.8** (`versionCode=26`, SHA-256 `ACB0FFD6CC77BCA9AF4C676833B63FC131F04B6FDAB53FA78A38ABC346F3DBC1`) acrescenta telemetria nativa SRT por direção: taxa, banda estimada, RTT, contadores de perda/retransmissão/descarte e fila. Também mostra a variação EWMA entre amostras de RTT de 1 s; isso é um indicador de estabilidade do RTT, não jitter de pacotes nem latência ponta a ponta. Build e instalação no NX809J passaram; a validação durante uma sessão está pendente.

O build **0.9.9** (`versionCode=27`, SHA-256 `67C386717A4DDC127D10FA2A972C836928BBD5D4784D95369EEDA837C4B7E21D`) adiciona perfis EGL Original (bypass de ajustes), Natural, Pouca luz, Estúdio e Manual, com brilho, contraste e saturação aplicados na GPU à prévia e à saída. Compilou e instalou no NX809J; inspeção visual da prévia/OBS e calibração dos perfis ainda estão pendentes. A webcam continua conectada ao PC.

O build **0.10.0** (`versionCode=28`, SHA-256 `4B627DFB6B981844A08304F47D087091BD0D92A8E08B7E41632B3CC872A2D9E3`) adiciona controle de gamma de 0,50 a 2,00 ao shader EGL e à interface Manual; o preset Pouca luz usa gamma 1,15. Original continua em bypass e os demais presets usam gamma neutro 1,00. Compilou e instalou no NX809J. A tela permaneceu bloqueada, portanto a inspeção visual, calibração e medição de custo GPU/térmico seguem pendentes. A webcam externa continua conectada somente ao PC.

O build atual **0.10.1** (`versionCode=29`, APK candidato SHA-256 `7929D66D056E83D63F8438B42575DDA9B291EC8B7E27CBC94E55756934FDEA97`) adiciona descoberta do agente PC por multicast UDP local. O Android mostra os agentes encontrados e preenche o endereço SRT; a conexão continua explícita. O agente anuncia apenas porta, latência e modo de vídeo, sem hostname, serial ou credenciais. Um build 0.10.1 anterior foi instalado; a substituição pelo APK candidato final falhou porque o armazenamento interno ficou abaixo do limite do instalador. O teste de recepção multicast também está pendente porque o telefone permaneceu bloqueado. A descoberta usa `239.255.42.99:39710`; `-DisableDiscovery` desliga os anúncios no agente.

O status detalhado é **10/87 tarefas concluídas**. Siga a ordem e marque cada critério somente com evidência no [plano oficial](docs/PROJECT_PLAN.md); consulte os [resultados de teste](docs/TEST_RESULTS.md).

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

O FFmpeg precisa incluir SRT e `libx264` ou `h264_mf`. O modo `doctor` confere esses recursos; `devices` apenas enumera fontes. O agente não inclui nem redistribui FFmpeg. Se o Firewall bloquear a rede, o script informa o limite e não cria regras automaticamente.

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

Para repetir o fluxo sintético PC → NX809J → receptor FFmpeg no PC com o APK debug atual, use `tools/phone_synthetic_roundtrip.ps1 -PcAddress 'IPV4_PRIVADO_DO_PC' -TraceTimestamps`. Para medir a idade de quadros sem salvar mídia, use `tools/measure_synthetic_roundtrip_latency.ps1 -PcAddress 'IPV4_PRIVADO_DO_PC' -DurationSeconds 24`. Para a EMEET física, sempre ligada por USB somente ao PC, use `tools/measure_physical_camera_roundtrip.ps1 -PcAddress 'IPV4_PRIVADO_DO_PC' -DeviceId 'cam-…' -DurationSeconds 30`; o harness mede a idade dos quadros e descarta o recorte em memória. Exige o telefone desbloqueado e autorizado por ADB; durante a sessão, mantém a tela acordada somente enquanto carrega por USB e restaura essa configuração ao sair. Não captura a tela, não grava imagem/vídeo/áudio e não altera o Firewall. CSV e diagnósticos ficam numa pasta temporária local.

Para repetir o ensaio integrado pelo OBS sem gravar, use `tools/obs_synthetic_roundtrip.ps1 -PcAddress 'IPV4_PRIVADO_DO_PC' -DurationSeconds 18`. O modo padrão usa fonte sintética; para webcam, informe `-CameraDeviceId 'cam-…' -CameraWidth 1280 -CameraHeight 720 -CameraFps 30`. O modo completo exige o NX809J desbloqueado, APK debug atual instalado, câmera conectada ao PC e OBS fechado. O harness cria uma cena temporária e consulta amostras em memória; não salva vídeo/áudio, não captura a tela do telefone e não altera regras do Firewall. A integração física no OBS foi confirmada no 0.9.7; uma amostra retornada mostrou a S600L em pé com rotação 0°. A interface do app ainda não foi inspecionada. Veja [latência física](docs/evidence/s600l_android_0.9.7_physical_latency_2026-12-06.md), [comparação sintética](docs/evidence/synthetic_latency_profile_comparison_2026-12-06.md), [S600L no telefone e OBS](docs/evidence/s600l_android_0.9.7_physical_roundtrip_2026-12-06.md) e [correção de rotação](docs/evidence/s600l_rotation_pc_probe_2026-12-06.md).

PC e telefone precisam estar na mesma rede local. O script não altera regras do firewall. Veja o progresso e as evidências em `docs/PROJECT_PLAN.md` e `docs/TEST_RESULTS.md`.
