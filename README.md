# Snapdragon Webcam Lab

Projeto para usar a EMEET S600L ligada por USB ao PC, enviar o vídeo ao REDMAGIC 11 Pro para processamento local e retornar a saída ao PC/OBS. A webcam não será conectada ao smartphone.

## Estado

O plano oficial com 87 tarefas marcáveis está em [docs/PROJECT_PLAN.md](docs/PROJECT_PLAN.md); a arquitetura está em [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). No momento, 5/87 tarefas têm evidência suficiente para serem marcadas como concluídas. O próximo trabalho é comprovar vídeo sintético PC → Android → OBS.

Há um receptor SRT Android provisório. O build atual usa `srtdroid 1.10.1` e compila com StreamPack `3.2.1`, mas o emissor ainda não foi ligado ao pipeline de vídeo. A fonte sintética e a reconexão SRT foram validadas em loopback no PC; a recepção no telefone e o retorno ao OBS ainda não foram demonstrados. A webcam S600L também não está disponível para validação física. Os números do protótipo Camera2 estão preservados como evidência histórica, sem representar desempenho do produto.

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

O build atual valida as dependências e o manifesto sem câmera; não valida ainda a conexão PC–telefone nem o processamento. Instruções finais de instalação serão publicadas em `REL-04`.

## Fonte sintética M1

Para gerar vídeo de teste sem conectar a webcam, execute `tools/synthetic_srt_source.ps1`. Ele cria um padrão de movimento com contador de quadros e áudio de tom, codifica H.264/AAC e abre um listener SRT local. O script exige FFmpeg com `libopenh264`, `drawtext` e SRT.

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
