# Snapdragon Webcam Lab

Projeto para usar a EMEET S600L ligada por USB ao PC, enviar o vídeo ao REDMAGIC 11 Pro para processamento local e retornar a saída ao PC/OBS. A webcam não será conectada ao smartphone.

## Estado

O plano oficial com 87 tarefas marcáveis está em [docs/PROJECT_PLAN.md](docs/PROJECT_PLAN.md); a arquitetura está em [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). **7/87 tarefas** têm evidência suficiente para serem marcadas como concluídas.

O APK debug 0.5.0 compila e está instalado no NX809J. O código liga a recepção SRT, o decoder Media3, um compositor EGL de identidade e uma fonte Surface do StreamPack para retorno SRT de vídeo. A atividade iniciou e o app abriu o socket de recepção; a tela bloqueada impediu inspeção visual. As sondas TCP/UDP chegaram ao telefone, mas duas tentativas de handshake SRT falharam, inclusive após corrigir a unidade da latência do FFmpeg. Ainda não há quadro confirmado atravessando PC → telefone → OBS. Áudio, reconexão, métricas e processamento além do shader de identidade também não foram validados. A EMEET S600L ainda não está disponível; use a fonte sintética até a validação física. Os números do protótipo Camera2 permanecem apenas como evidência histórica.

O status detalhado é **7/87 tarefas concluídas**. Siga a ordem e marque cada critério somente com evidência no [plano oficial](docs/PROJECT_PLAN.md); consulte os [resultados de teste](docs/TEST_RESULTS.md).

## Arquitetura-alvo

1. Conectar a webcam por USB ao computador.
2. O agente Windows captura e envia vídeo e áudio pela rede local.
3. O Android recebe os quadros, processa-os no telefone e envia o resultado ao PC.
4. O OBS recebe a imagem processada no PC.

O plano inclui modo sem IA, filtros GPU, perfis, efeitos faciais, proteção contra falhas, áudio sincronizado, diagnósticos, controles UVC/HID no PC e validação por fases. Veja os critérios e o status por tarefa no plano.

## Histórico do protótipo antigo

O protótipo Camera2 foi removido em `AND-01`. O APK não pede a permissão `CAMERA`; contém uma tela de conexão e um receptor SRT experimental. Ainda não há prova de recepção, processamento ou retorno de vídeo pelo fluxo de rede.

## Construção

O app pode ser compilado com JDK 17+ e Android SDK 37. O build usa Gradle 9.4.1, AGP 9.2.1 e Kotlin 2.4.10. O APK de depuração é direcionado a `arm64-v8a`, a arquitetura do NX809J:

```powershell
.\gradlew.bat assembleDebug
```

O build atual valida a compilação, as dependências e o manifesto sem câmera; não comprova ainda o caminho de rede nem a saída no OBS. As instruções de instalação e configuração do produto serão finalizadas em `REL-04`.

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

O modo padrão abre um listener no PC; no telefone use `srt://IPV4_PRIVADO_DO_PC:9998?mode=caller&latency=120&payload_size=1316`:

```powershell
# substitua pelo IPv4 privado da interface do PC que alcança o telefone
.\tools\synthetic_srt_source.ps1 -BindAddress 'IPV4_PRIVADO_DO_PC'
```

Para testar o telefone como listener, coloque no app `srt://IPV4_DO_TELEFONE:9998?mode=listener&latency=120&payload_size=1316` e inicie o PC como caller:

```powershell
.\tools\synthetic_srt_source.ps1 -Mode caller -DestinationAddress 'IPV4_DO_TELEFONE'
```

PC e telefone precisam estar na mesma rede local. O script não altera regras do firewall. Veja o progresso e as evidências em `docs/PROJECT_PLAN.md` e `docs/TEST_RESULTS.md`.
