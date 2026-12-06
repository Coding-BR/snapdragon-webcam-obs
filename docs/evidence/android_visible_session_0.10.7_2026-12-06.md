# Sessão visível Android 0.10.7 — 2026-12-06

## Mudança

`MainActivity` aplica `WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON` enquanto a entrada PC → telefone ou o retorno telefone → PC está solicitado. Remove a flag quando as sessões param, a configuração inicial falha ou as tentativas de reconexão se esgotam. A rotina está condicionada ao estado real das duas conexões, sem manter a tela acesa quando ambas estão paradas.

A [documentação oficial Android](https://developer.android.com/develop/background-work/background-tasks/awake/screen-on) define que a flag mantém a tela ativa apenas enquanto a Activity está visível e permite desligamento normal da tela quando o app vai para segundo plano. Portanto, esta mudança ajuda uma sessão operada com o app visível; não implementa suporte a tela apagada ou execução contínua em background e não mede impacto de latência.

## Build e instalação

- `:app:assembleDebug`: sucesso.
- APK: `app/build/outputs/apk/debug/app-debug.apk`.
- Versão: `0.10.7` (`versionCode=35`, Android API 36 no NX809J).
- Tamanho: 24.937.015 bytes.
- SHA-256: `482B531C9DC94543818847E8EF83D8C0E2584463FB96EF84E4D77EF7DFA9EFD6`.
- `adb install -r -d`: `Success`; `dumpsys package` confirmou a versão 0.10.7.

## Limites da validação

Após instalar, `dumpsys window` mostrou `NotificationShade` como janela em foco e `mDreamingLockscreen=true`. O app não foi iniciado. Nenhuma conexão SRT, webcam, áudio ou captura foi executada. Assim, build e instalação foram confirmadas; o comportamento em runtime e a estabilidade da sessão permanecem pendentes. A webcam externa continua ligada somente ao PC; o telefone recebe os dados pela rede local.

O plano continua em 10/87 tarefas concluídas; esta mudança não satisfaz critério de integração funcional nem o alvo de latência p95 ≤250 ms.
