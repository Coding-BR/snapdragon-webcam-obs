# Snapdragon Webcam Lab

Projeto para usar a EMEET S600L ligada por USB ao PC, enviar o vídeo ao REDMAGIC 11 Pro para processamento local e retornar a saída ao PC/OBS. A webcam não será conectada ao smartphone.

## Estado

O plano oficial com 87 tarefas marcáveis está em [docs/PROJECT_PLAN.md](docs/PROJECT_PLAN.md); a arquitetura está em [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). **10/87 tarefas** têm evidência suficiente para serem marcadas como concluídas.

O APK debug **0.9.4** (`versionCode=22`) está instalado no NX809J/API 36; SHA-256: `AE060001A6EF6A69432174DE92057206C858F96E42912C9829FD3CB4FCF19736`. O perfil SRT de 60 ms, o buffer OBS de 0 MB e a fila Android limitada completaram um round-trip físico de 60 s da EMEET S600L em 720p30, com 30 FPS e amostras OBS distintas. A captura da webcam no PC agora aplica rotação de 180° por padrão, conforme o problema de imagem invertida relatado; uma sonda local da S600L continuou decodificando 720p30 após o filtro. Ainda falta confirmação visual do feed físico no OBS. Um padrão sintético rotulado chegou na orientação correta; a imagem física não foi salva nem inspecionada visualmente. A idade nominal anterior do padrão sintético foi estimada em **156 ms**, mas os relógios do telefone e PC não foram calibrados entre si; esse valor não é uma medição precisa. O plano segue em **10/87 tarefas**, M1 **2/7**. Evidência: [rotação da S600L](docs/evidence/s600l_rotation_pc_probe_2026-12-06.md), [baixa latência](docs/evidence/s600l_low_latency_orientation_2026-12-06.md), [round-trip físico](docs/evidence/s600l_phone_obs_roundtrip_2026-12-06.md) e [plano](docs/PROJECT_PLAN.md).
O APK debug **0.9.4** (`versionCode=22`) está instalado no NX809J/API 36; SHA-256: `AE060001A6EF6A69432174DE92057206C858F96E42912C9829FD3CB4FCF19736`. O perfil SRT de 60 ms, o buffer OBS de 0 MB e a fila Android limitada completaram um round-trip físico anterior de 60 s da EMEET S600L em 720p30. A captura no PC agora aplica rotação de 180° por padrão; a rota física com essa rotação processou 450 quadros no NX809J e os devolveu a um receptor FFmpeg local, sem salvar imagens. Ainda falta confirmação visual do feed físico no OBS; a automação atual do OBS parou no diálogo de recuperação e não concluiu nova captura. Um padrão sintético rotulado chegou na orientação correta. A idade nominal anterior de **156 ms** não é precisa, pois os relógios do telefone e PC não foram calibrados entre si. O plano segue em **10/87 tarefas**, M1 **2/7**. Evidência: [retorno físico após rotação](docs/evidence/s600l_phone_return_ffmpeg_probe_2026-12-06.md), [rotação da S600L](docs/evidence/s600l_rotation_pc_probe_2026-12-06.md), [baixa latência](docs/evidence/s600l_low_latency_orientation_2026-12-06.md) e [plano](docs/PROJECT_PLAN.md).

O status detalhado é **10/87 tarefas concluídas**. Siga a ordem e marque cada critério somente com evidência no [plano oficial](docs/PROJECT_PLAN.md); consulte os [resultados de teste](docs/TEST_RESULTS.md).

## Arquitetura-alvo

1. Conectar a webcam por USB ao computador.
2. O agente Windows captura e envia vídeo e áudio pela rede local.
3. O Android recebe os quadros, processa-os no telefone e envia o resultado ao PC.
4. O OBS recebe a imagem processada no PC.

O plano inclui modo sem IA, filtros GPU, perfis, efeitos faciais, proteção contra falhas, áudio sincronizado, diagnósticos, controles UVC/HID no PC e validação por fases. Veja os critérios e o status por tarefa no plano.

## Histórico do protótipo antigo

O protótipo Camera2 foi removido em `AND-01`. O APK não pede a permissão `CAMERA`; contém uma tela de conexão e um receptor SRT experimental. Handshake, decodificação, composição EGL e retorno H.264 foram exercitados com fontes sintéticas. A S600L também percorreu o caminho físico PC → telefone → OBS em 720p30; uma interrupção controlada da fonte foi seguida por retomada do player e novos quadros no OBS. Um ensaio sintético estimou 156 ms entre a abertura de entrada SRT e o quadro OBS; latência da exposição física, áudio sincronizado e duração prolongada continuam pendentes.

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

No campo de entrada do app use `srt://IP_PRIVADO_DO_PC:9998?mode=caller`. Para uma câmera conectada por USB ao PC, use `-Mode camera -DeviceId 'cam-…'` com as mesmas opções `-TransportMode listener -BindAddress`; por padrão, `-CameraRotationDegrees 180` corrige a imagem invertida antes do envio. Passe `-CameraRotationDegrees 0` se a câmera já estiver na posição correta. A webcam não se conecta ao telefone.

O agente foi verificado no Windows PowerShell 5.1, incluído no Windows, e no PowerShell 7.

O modo `synthetic` gera um padrão de teste 1280×720/30 com H.264 por MPEG-TS/SRT. Pare com `Ctrl+C` ou limite o ensaio com `-RunDurationSeconds 10`. `-Mode devices` mostra nomes e IDs locais calculados por hash do moniker, sem exibir o identificador bruto. Consulte formatos com `-Mode formats -DeviceId 'cam-…'`; inicie a câmera com `-Mode camera -DeviceId 'cam-…' -TransportMode listener -BindAddress 'IP_PRIVADO_DO_PC'`. Também é possível selecionar pelo nome se ele for único. A S600L foi enumerada, capturada no PC e validada no caminho até o OBS; veja [captura local](docs/evidence/s600l_pc_capture_probe_2026-12-06.md), [rotação no PC](docs/evidence/s600l_rotation_pc_probe_2026-12-06.md) e [round-trip físico](docs/evidence/s600l_phone_obs_roundtrip_2026-12-06.md).

O FFmpeg precisa incluir SRT e `libx264` ou `h264_mf`. O modo `doctor` confere esses recursos; `devices` apenas enumera fontes. O agente não inclui nem redistribui FFmpeg. Se o Firewall bloquear a rede, o script informa o limite e não cria regras automaticamente.

## Fonte sintética M1

Para gerar vídeo de teste sem conectar a webcam, execute `tools/synthetic_srt_source.ps1`. Ele cria um padrão de movimento com contador de quadros e áudio de tom, codifica H.264/AAC e abre um listener SRT local. O FFmpeg precisa ter SRT, `drawtext` e o encoder H.264 `libopenh264` ou `libx264`; o script escolhe o encoder disponível e usa parâmetros de baixa latência para `libx264`.

O modo padrão abre um listener no PC; no telefone use `srt://IPV4_PRIVADO_DO_PC:9998?mode=caller&latency=60000&payload_size=1316&transtype=live&messageapi=1`. O perfil atual usa 60 ms; o parâmetro SRT `latency` da URL é em microssegundos (60 ms = 60000):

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

Para repetir o fluxo sintético PC → NX809J → receptor FFmpeg no PC com o APK 0.9.4, use `tools/phone_synthetic_roundtrip.ps1 -PcAddress 'IPV4_PRIVADO_DO_PC' -TraceTimestamps`. O script exige um único aparelho ADB autorizado e desbloqueado, inicia os listeners e a Activity debug, limpa o log anterior, verifica H.264 recebido, submissões à superfície de encoder, percentis EGL, amostras atuais de recursos e monotonicidade de PTS/DTS, e encerra a Activity debug. Ele se recusa a iniciar se não confirmar o desbloqueio; não captura a tela, não usa webcam e não altera o Firewall. Os logs ficam numa pasta temporária local.

Para repetir o ensaio integrado sem gravar, use `tools/obs_synthetic_roundtrip.ps1 -PcAddress 'IPV4_PRIVADO_DO_PC' -DurationSeconds 18`. O modo padrão usa fonte sintética; para webcam, informe `-CameraDeviceId 'cam-…' -CameraWidth 1280 -CameraHeight 720 -CameraFps 30`. Para testar recuperação, acrescente `-InterruptAfterSeconds 12 -InterruptDurationSeconds 5 -DurationSeconds 36`. O modo completo exige o NX809J desbloqueado, APK 0.9.4 instalado, câmera conectada ao PC e OBS fechado. `-ObsOnly` valida apenas a recepção local e não conta como round-trip do Android. O harness cria uma cena temporária, consulta amostras de vídeo apenas em memória, desativa temporariamente as fontes de áudio do OBS, encerra o processo que abriu e verifica a restauração byte a byte da configuração WebSocket e da coleção de cenas. Não salva vídeo/áudio, não captura a tela do telefone e não altera regras do Firewall. Para um ensaio sintético de orientação/idade do quadro, `-SyntheticScreenshotPath` grava somente uma amostra gerada e `-SyntheticScreenshotIndex` escolhe a amostra; não use esses parâmetros no modo de câmera. Veja [evidência sintética](docs/evidence/android_0.9.3_obs_integration_2026-12-02.md), [baixa latência e orientação](docs/evidence/s600l_low_latency_orientation_2026-12-06.md) e [evidência física](docs/evidence/s600l_phone_obs_roundtrip_2026-12-06.md).

PC e telefone precisam estar na mesma rede local. O script não altera regras do firewall. Veja o progresso e as evidências em `docs/PROJECT_PLAN.md` e `docs/TEST_RESULTS.md`.
