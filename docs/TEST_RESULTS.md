# Evidência histórica do protótipo Camera2 (legado)

Este registro não comprova a arquitetura do produto. O protótipo usava a câmera interna do telefone; será substituído pelo fluxo PC → Android → PC/OBS. Os valores abaixo não são metas ou resultados da webcam S600L.

Data: 2026-12-02

## Ambiente

- REDMAGIC 11 Pro / NX809J, Android 16 (API 36), conectado via ADB.
- EMEET S600L indisponível; nenhuma validação UVC/HID foi possível.

## Resultado

- **LEGACY-01** — `:app:assembleDebug` concluiu e o APK debug 0.1.0 foi instalado no NX809J após ajustes de Camera2 e WindowInsets.
- **LEGACY-02** — A prévia Camera2 funcionou em 1280×720 com análise YUV 640×360. Uma leitura pontual mostrou 14,3 FPS e p95 de 70 ms entre quadros analisados. Não foi ensaio de duração.
- **LEGACY-03** — O APK corrigido foi instalado. O bloqueio de tela impediu a inspeção final da interface.
- Nenhum teste de 30/60 minutos, transmissão para OBS, máscara facial, aceleração GPU/NPU ou webcam foi executado.

## Correção do escopo — 2026-12-02

- **ARCH-01/02/03** — Fluxo confirmado pelo usuário: webcam USB no PC; telefone processa o fluxo recebido do PC; saída volta ao PC/OBS. O PDF V3 foi conferido integralmente e suas metas foram mantidas, com a captura e os controles da câmera movidos para Windows.
- **Limitação atual** — Não há implementação nem evidência de rede no fluxo acordado. A webcam S600L não está disponível. Próximo marco é SPIKE-01 a SPIKE-07 com fonte sintética.
