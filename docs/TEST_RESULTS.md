# Registro inicial de validação

Data: 2026-12-02

## Ambiente

- REDMAGIC 11 Pro / NX809J, Android 16 (API 36), conectado via ADB.
- EMEET S600L indisponível; nenhuma validação UVC/HID foi possível.

## Resultado

- **BASE-02** — `:app:assembleDebug` concluído e APK debug 0.1.0 instalado no NX809J após os ajustes de Camera2 e WindowInsets.
- **BASE-03** — Na primeira abertura, a prévia Camera2 funcionou em 1280×720 com análise YUV 640×360. Uma leitura pontual da análise mostrou 14,3 FPS e p95 de 70 ms entre quadros. A estabilidade térmica requer um ensaio de duração.
- **BASE-04** — O APK com a rotação e os insets corrigidos foi instalado. O bloqueio de tela impediu a inspeção final da interface, que segue pendente.
- Nenhum teste de 30/60 minutos, transmissão para OBS, máscara facial, aceleração GPU/NPU ou webcam foi executado.
