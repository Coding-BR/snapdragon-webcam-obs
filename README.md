# Snapdragon Webcam Lab

Protótipo Android em Kotlin para validar no REDMAGIC 11 Pro (NX809J) o caminho de captura e diagnóstico antes de existir a webcam EMEET S600L. No estágio atual, a fonte temporária é a câmera interna do telefone.

## Estado atual

- Prévia local via Camera2 usando a câmera frontal ou traseira.
- Análise de quadros YUV em baixa resolução, com FPS, p95 do intervalo entre quadros e luminância média estimada.
- Sem gravação de quadros ou vídeo, conexão de rede, envio de dados, root ou comandos ao firmware.
- A webcam USB/UVC, controles HID, efeitos faciais, processamento GPU/NPU e saída para OBS ainda não foram implementados nem validados.

## Compilar e instalar

Requisitos: JDK 17+, Android SDK Platform 36 e um dispositivo Android 9 ou posterior.

```powershell
.\gradlew.bat assembleDebug
adb install -r app\build\outputs\apk\debug\app-debug.apk
adb shell am start -n com.codingbr.snapdragonweblab/.MainActivity
```

Na primeira abertura, conceda a permissão de câmera no próprio Android. A permissão é usada somente para a prévia e a análise local.

## Organização

- `FrameSource`: contrato de fonte de quadros para manter Camera2 e futura captura UVC separadas.
- `Camera2PhoneSource`: backend provisório da câmera interna, usado para validar o pipeline no aparelho.
- `MainActivity`: prévia e métricas locais.
- [Plano do projeto](docs/PROJECT_PLAN.md) com checklist, ordem de implementação e critérios de aceitação da V3.
- [Registro de validação](docs/TEST_RESULTS.md) com resultados vinculados às tarefas do plano.

## Próxima etapa

Confirmar no NX809J a prévia corrigida (BASE-04) e entregar quadros com timestamps ao pipeline comum (PIPE-01). A câmera interna permite avançar no compositor, no OBS e nos efeitos faciais enquanto a S600L não estiver disponível.
