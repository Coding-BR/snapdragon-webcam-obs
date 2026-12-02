# Registro inicial de validação

Data: 2026-12-02

## Ambiente

- REDMAGIC 11 Pro / NX809J, Android 16 (API 36), conectado via ADB.
- EMEET S600L indisponível; nenhuma validação UVC/HID foi possível.

## Resultado

- `:app:assembleDebug`: concluído com sucesso após os ajustes de Camera2 e WindowInsets.
- APK debug instalado no NX809J.
- Na primeira abertura, a prévia Camera2 funcionou em 1280×720 com análise YUV 640×360; uma leitura pontual mostrou 14,3 FPS e p95 de intervalo de 70 ms. Essa captura foi curta e não representa benchmark nem comprova estabilidade térmica.
- A implementação de rotação e insets foi corrigida seguindo as referências Android. O APK corrigido compilou e foi instalado; a tela ficou bloqueada antes da inspeção visual final, então a apresentação corrigida ainda precisa de confirmação ao desbloquear o aparelho.
- Nenhum teste de 30/60 minutos, transmissão para OBS, máscara facial, aceleração GPU/NPU ou webcam foi executado.
