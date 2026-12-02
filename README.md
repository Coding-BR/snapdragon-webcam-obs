# Snapdragon Webcam Lab

Projeto para usar a EMEET S600L ligada por USB ao PC, enviar o vídeo ao REDMAGIC 11 Pro para processamento local e retornar a saída ao PC/OBS. A webcam não será conectada ao smartphone.

## Estado

O plano oficial com 87 tarefas marcáveis está em [docs/PROJECT_PLAN.md](docs/PROJECT_PLAN.md); a arquitetura está em [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). No momento, 4/87 tarefas têm evidência suficiente para serem marcadas como concluídas. O próximo trabalho é comprovar vídeo sintético PC → Android → OBS.

Há um receptor SRT Android provisório que compila e foi instalado no NX809J, mas sua recepção de rede e o retorno ao OBS ainda não foram demonstrados. A webcam S600L também não está disponível para validação física. Os números do protótipo Camera2 estão preservados como evidência histórica, sem representar desempenho do produto.

## Arquitetura-alvo

1. Conectar a webcam por USB ao computador.
2. O agente Windows captura e envia vídeo e áudio pela rede local.
3. O Android recebe os quadros, processa-os no telefone e envia o resultado ao PC.
4. O OBS recebe a imagem processada no PC.

O plano inclui modo sem IA, filtros GPU, perfis, efeitos faciais, proteção contra falhas, áudio sincronizado, diagnósticos, controles UVC/HID no PC e validação por fases. Veja os critérios e o status por tarefa no plano.

## Histórico do protótipo antigo

O protótipo Camera2 foi removido em `AND-01`. O APK não pede a permissão `CAMERA`; contém uma tela de conexão e um receptor SRT experimental. Ainda não há prova de recepção, processamento ou retorno de vídeo pelo fluxo de rede.

## Construção

O app pode ser compilado com JDK 17+ e Android SDK 36:

```powershell
.\gradlew.bat assembleDebug
```

O build atual valida a compilação e o manifesto sem câmera; não valida ainda a conexão PC–telefone nem o processamento. Instruções finais de instalação serão publicadas em `REL-04`.
