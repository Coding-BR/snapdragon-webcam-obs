# Auditoria preliminar do candidato `face-ml` — 2026-12-06

## Resultado

O repositório [`ducanh3005/face-ml`](https://github.com/ducanh3005/face-ml) pode servir de referência para portar inferência TFLite local de detecção e malha facial. Não foi incorporado ao APK nem aprovado para M6.

## Evidência examinada

- Snapshot Git: `62c8d7fb948be7d048eb0f348c1ce521dfa445a6`, último commit em 2022-09-29.
- O projeto declara Apache-2.0 e contém módulos Android para detecção e malha. O módulo de landmarks configura 468 pontos; não é a malha de 478 pontos que às vezes é associada a modelos Face Landmarker mais recentes.
- Runtime declarado: TensorFlow Lite `2.7.0`, TensorFlow Lite Support `0.3.1`; wrapper Gradle `7.0.2`, Android Gradle Plugin `7.0.4`, compileSdk 31. O app atual usa uma cadeia Android/Gradle mais recente; integrar sem atualização e revisão de compatibilidade pode aumentar conflitos e riscos de manutenção.
- Pesos presentes no snapshot: `face_detection_short_range.tflite` (229.032 bytes, SHA-256 `3BC182EB9F33925D9E58B5C8D59308A760F4ADEA8F282370E428C51212C26633`) e `face_landmark.tflite` (1.241.896 bytes, SHA-256 `C603FA6149219A3E9487DC9ABD7A0C24474C77263273D24868378CDF40AA26D1`).
- O README estima aumento de aproximadamente 7,5 MB no projeto integrado. Essa estimativa não foi reproduzida no APK deste projeto.

## Decisão e pendências

Não adicionar ainda. Antes de selecionar o runtime/modelo para o NX809J, identificar a origem e licença aplicáveis a cada peso, comparar com opções mantidas e compatíveis com o app, conferir ABI/delegates disponíveis e medir FPS, latência, memória e temperatura no aparelho. Não foi executada inferência nem benchmark neste telefone; tamanho pequeno dos arquivos não demonstra desempenho.

O código de produção precisa fornecer resultados assíncronos associados ao PTS do quadro e alimentar o compositor EGL com política fail-closed. Este candidato, sozinho, não implementa a proteção de saída exigida por `FACE-06`; a saída nunca pode revelar quadros crus quando tracking falhar ou ficar vencido.

**Estado do plano:** `FACE-01` continua aberto. Nenhuma caixa foi marcada.
