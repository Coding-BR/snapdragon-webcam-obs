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

## AND-01 — Remoção da câmera do telefone — 2026-12-02

- Build `:app:assembleDebug` concluído com JDK 21 e Android SDK 36; APK debug 0.2.0 instalado no NX809J / Android 16. SHA-256: `A922E4518ABCE1488CE54B2718532A4632B98757A91D0768DD5022888B40F172`.
- **Verificação do manifesto** — Manifesto mesclado do APK não contém `android.permission.CAMERA` nem `android.hardware.camera.any`. As referências Camera2 e `SurfaceTexture` foram removidas de `app/src`.
- **Resultado** — AND-01 concluído. A inspeção visual da tela final segue pendente porque a tela do telefone está bloqueada; esse ponto não altera a verificação do manifesto.

## M1 — Investigação inicial de transporte SRT — 2026-12-02

- **Ambiente** — NX809J em `192.168.0.193/24`, PC em `192.168.0.237/24`; Windows classifica Ethernet como perfil **Público**.
- **Ferramentas** — AndroidSrtPlayer upstream compilou com sucesso (APK debug) e foi instalado temporariamente. A cópia de trabalho não faz parte do produto. FFmpeg BtbN LGPL `9.0.2-39-g7adfbe40dc` foi usado localmente; o ZIP teve SHA-256 conferido contra o manifesto Winget.
- **Resultado limitado** — Um SRT listener local no PC aceitou tráfego de teste loopback por cerca de 3,1 s. Nenhum padrão foi confirmado visualmente no REDMAGIC; portanto a recepção pelo telefone e o round-trip ao OBS seguem pendentes.
- **Bloqueio observado** — O Windows tem regras inbound de bloqueio para o executável FFmpeg de teste no perfil Público. Nenhuma regra foi aberta nem o perfil de rede foi alterado. A regra temporária restrita ao IP do telefone e UDP 9998 aguarda autorização do usuário.
- **Limpeza** — O APK da demo foi removido do telefone. Os arquivos de teste permanecem na pasta local ignorada `/tmp/`. A remoção das duas regras inbound `Block` geradas para o executável FFmpeg retornou `Acesso negado` porque o shell não é administrador; as regras continuam bloqueando esse executável, e nenhuma exceção permissiva foi criada.
