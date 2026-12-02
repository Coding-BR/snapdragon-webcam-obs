# Snapdragon Webcam Lab

Projeto para usar a EMEET S600L ligada por USB ao PC, enviar o vídeo ao REDMAGIC 11 Pro para processamento local e retornar a saída ao PC/OBS. A webcam não será conectada ao smartphone.

## Estado

O plano oficial com 87 tarefas marcáveis está em [docs/PROJECT_PLAN.md](docs/PROJECT_PLAN.md); a arquitetura está em [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). **8/87 tarefas** têm evidência suficiente para serem marcadas como concluídas.

O APK debug atual 0.8.7 (`versionCode=15`) compila e foi instalado no NX809J/API 36. SHA-256: `BF4DD47184DC54F73BB3417F2BC4DA5F165F0635ADB764519022773DC91157B1`. Ele calcula FPS decodificados por janela monotônica e tenta reconectar à entrada SRT após erro/fim do fluxo, com até cinco tentativas em 1, 2, 4, 8 e 15 segundos; tocar **Parar** cancela novas tentativas. O build passou, mas a recuperação aguarda ensaio dinâmico com o aparelho desbloqueado. A medição dinâmica do FPS também segue pendente. O caminho limpa a fonte SRT anterior antes de abrir outra. O `singleTop` e os comandos `onNewIntent` foram verificados com uma única Activity. A sonda local SRT `FILE`/buffer API passou duas vezes (12 bytes); em `LIVE`/Message API, essa sonda local ainda falha na recepção e não é prova do fluxo de vídeo. No reteste 0.8.5 de 02/12/2026, um ensaio sintético de 18 s atravessou PC → NX809J → OBS: o FFmpeg enviou 539 quadros, o Android confirmou recepção/encoder e o OBS gravou H.264 1280×720/30 com hashes variáveis. O MP4 foi apagado porque continha faixa AAC das entradas globais do OBS. `SPIKE-04` continua aberto para timestamps/latência ponta a ponta, recuperação após queda e decisão de áudio. Não houve captura de tela nem uso da webcam física. A EMEET S600L ainda não foi validada; o progresso oficial permanece **8/87 tarefas**, com M1 em **2/7**. Veja [docs/TEST_RESULTS.md](docs/TEST_RESULTS.md).

O status detalhado é **8/87 tarefas concluídas**. Siga a ordem e marque cada critério somente com evidência no [plano oficial](docs/PROJECT_PLAN.md); consulte os [resultados de teste](docs/TEST_RESULTS.md).

## Arquitetura-alvo

1. Conectar a webcam por USB ao computador.
2. O agente Windows captura e envia vídeo e áudio pela rede local.
3. O Android recebe os quadros, processa-os no telefone e envia o resultado ao PC.
4. O OBS recebe a imagem processada no PC.

O plano inclui modo sem IA, filtros GPU, perfis, efeitos faciais, proteção contra falhas, áudio sincronizado, diagnósticos, controles UVC/HID no PC e validação por fases. Veja os critérios e o status por tarefa no plano.

## Histórico do protótipo antigo

O protótipo Camera2 foi removido em `AND-01`. O APK não pede a permissão `CAMERA`; contém uma tela de conexão e um receptor SRT experimental. Handshake, decodificação, composição EGL e retorno H.264 foram exercitados com fontes sintéticas. Uma gravação OBS sustentada confirmou a chegada de conteúdo sintético variável; timestamps de ponta a ponta, recuperação e áudio continuam pendentes.

## Construção

O app pode ser compilado com JDK 17+ e Android SDK 37. O build usa Gradle 9.4.1, AGP 9.2.1 e Kotlin 2.4.10. O APK de depuração é direcionado a `arm64-v8a`, a arquitetura do NX809J:

```powershell
.\gradlew.bat assembleDebug
```

O build valida compilação, dependências e manifesto sem permissão de câmera. A evidência separada de integração confirma um round-trip sintético até uma gravação OBS; isso ainda não comprova latência, recuperação, sincronismo A/V nem operação com a S600L. As instruções de instalação e configuração do produto serão finalizadas em `REL-04`.

No APK debug, os eventos de conexão SRT, estado do Media3, resolução e quadros EGL ficam somente no armazenamento privado do telefone. Leia-os pelo ADB com `adb shell run-as com.codingbr.snapdragonweblab cat files/srt_diagnostics.log`; não há envio automático desses dados.

## Agente local do Windows

O agente inicial é um CLI PowerShell que usa um FFmpeg instalado no PC. Não requer conta ou serviço em nuvem e não altera o Firewall. O REDMAGIC deve estar na mesma rede; configure o receptor do app como listener SRT na porta 9998 e use o IP privado do telefone como destino:

```powershell
powershell.exe -NoProfile -File .\tools\pc_agent.ps1 -Mode doctor
powershell.exe -NoProfile -File .\tools\pc_agent.ps1 -Mode devices
powershell.exe -NoProfile -File .\tools\pc_agent.ps1 -Mode synthetic -PhoneAddress 'IP_PRIVADO_DO_TELEFONE' -Port 9998
```

O agente foi verificado no Windows PowerShell 5.1, incluído no Windows, e no PowerShell 7.

O modo `synthetic` envia um padrão de teste 1280×720/30 com H.264 por MPEG-TS/SRT. Pare com `Ctrl+C` ou limite o ensaio com `-RunDurationSeconds 10`. `-Mode devices` mostra nomes e IDs locais calculados por hash do moniker, sem exibir o identificador bruto. Consulte formatos com `-Mode formats -DeviceId 'cam-…'`; inicie a câmera com `-Mode camera -DeviceId 'cam-…' -PhoneAddress 'IP_PRIVADO_DO_TELEFONE'`. Também é possível selecionar pelo nome se ele for único. A EMEET S600L ainda não está disponível, então captura, formatos e estabilidade física seguem sem validação.

O FFmpeg precisa incluir SRT e `libx264` ou `h264_mf`. O modo `doctor` confere esses recursos; `devices` apenas enumera fontes. O agente não inclui nem redistribui FFmpeg. Se o Firewall bloquear a rede, o script informa o limite e não cria regras automaticamente.

## Fonte sintética M1

Para gerar vídeo de teste sem conectar a webcam, execute `tools/synthetic_srt_source.ps1`. Ele cria um padrão de movimento com contador de quadros e áudio de tom, codifica H.264/AAC e abre um listener SRT local. O FFmpeg precisa ter SRT, `drawtext` e o encoder H.264 `libopenh264` ou `libx264`; o script escolhe o encoder disponível e usa parâmetros de baixa latência para `libx264`.

O modo padrão abre um listener no PC; no telefone use `srt://IPV4_PRIVADO_DO_PC:9998?mode=caller&latency=120000&payload_size=1316&transtype=live&messageapi=1`. O parâmetro SRT `latency` da URL é em microssegundos (120 ms = 120000):

```powershell
# substitua pelo IPv4 privado da interface do PC que alcança o telefone
.\tools\synthetic_srt_source.ps1 -BindAddress 'IPV4_PRIVADO_DO_PC'
```

Para testar o telefone como listener, coloque no app `srt://IPV4_DO_TELEFONE:9998?mode=listener&latency=120000&payload_size=1316&transtype=live&messageapi=1` e inicie o PC como caller:

```powershell
.\tools\synthetic_srt_source.ps1 -Mode caller -DestinationAddress 'IPV4_DO_TELEFONE'
```

No APK **debug**, o MCP/ADB pode configurar as duas pernas sem tocar na interface. Inicie primeiro um listener SRT no PC para o retorno; depois lance a atividade com os endereços locais:

```powershell
adb shell am start -n com.codingbr.snapdragonweblab/.MainActivity `
  -a com.codingbr.snapdragonweblab.DEBUG_CONNECT `
  --es debug_input_endpoint 'srt://IPV4_DO_TELEFONE:38627?mode=listener' `
  --es debug_output_endpoint 'srt://IPV4_DO_PC:38628?mode=caller'
```

O app abre a entrada PC → telefone e inicia automaticamente a saída quando recebe o primeiro quadro. Envie o padrão sintético para a porta 38627 e confira no receptor PC a saída da porta 38628. Essa ação é habilitada somente em build debug; não abre a webcam nem captura a tela do telefone.

PC e telefone precisam estar na mesma rede local. O script não altera regras do firewall. Veja o progresso e as evidências em `docs/PROJECT_PLAN.md` e `docs/TEST_RESULTS.md`.
