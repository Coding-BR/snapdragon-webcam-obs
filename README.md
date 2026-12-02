# Snapdragon Webcam Lab

Projeto para usar a EMEET S600L ligada por USB ao PC, enviar o vídeo ao REDMAGIC 11 Pro para processamento local e retornar a saída ao PC/OBS. A webcam não será conectada ao smartphone.

## Estado

O plano oficial está em [docs/PROJECT_PLAN.md](docs/PROJECT_PLAN.md) e a arquitetura acordada em [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). A captura Camera2 que existia era apenas um protótipo anterior e não faz parte do fluxo pretendido. O próximo trabalho é comprovar o transporte de vídeo sintético PC → Android → OBS.

Ainda não há implementação funcional do fluxo final. A webcam S600L também não está disponível para validação física. Os números do protótipo Camera2 estão preservados como evidência histórica, sem representar desempenho do produto.

## Arquitetura-alvo

1. Conectar a webcam por USB ao computador.
2. O agente Windows captura e envia vídeo e áudio pela rede local.
3. O Android recebe os quadros, processa-os no telefone e envia o resultado ao PC.
4. O OBS recebe a imagem processada no PC.

O plano inclui modo sem IA, filtros GPU, perfis, efeitos faciais, proteção contra falhas, áudio sincronizado, diagnósticos, controles UVC/HID no PC e validação por fases. Veja os critérios e o status por tarefa no plano.

## Histórico do protótipo antigo

O app Camera2 anterior ainda existe no código, mas será removido ao executar `AND-01`. Ele pediu permissão para a câmera interna do telefone e não deve ser tratado como teste da webcam USB, do transporte de rede ou do OBS.

## Construção

O protótipo antigo pode ser compilado com JDK 17+ e Android SDK 36:

```powershell
.\gradlew.bat assembleDebug
```

Esse comando só valida o protótipo Camera2 atual até `AND-01` ser concluído. Instruções finais de instalação serão publicadas em `REL-04`.
