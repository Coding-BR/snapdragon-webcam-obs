# Descoberta PC→Android: seleção explícita da interface multicast

Data: 2026-12-06
Build: Android 0.10.5 (`versionCode=33`)
Escopo: anúncio local; sem fluxo de vídeo ou câmera

## Mudança

O receptor Android consultava o `ConnectivityManager` para identificar a rede ativa e ingressar no grupo `239.255.42.99:39710` na interface informada por `LinkProperties`. O `MulticastSocket` agora recebe a mesma `NetworkInterface` em `setNetworkInterface` e em `joinGroup(SocketAddress, NetworkInterface)`. Foi adicionada a permissão normal `ACCESS_NETWORK_STATE`; o `MulticastLock` continua ativo somente enquanto o receptor fica aberto. Um evento local informa a interface escolhida e outro registra o primeiro datagrama, sem registrar conteúdo do anúncio.

Esse uso segue as APIs oficiais do Android: [ingressar num grupo multicast numa interface escolhida](https://developer.android.com/reference/java/net/MulticastSocket#joinGroup%28java.net.SocketAddress%2Cjava.net.NetworkInterface%29) e [obter propriedades da rede ativa](https://developer.android.com/reference/android/net/ConnectivityManager#getLinkProperties%28android.net.Network%29).

## Evidência anterior à correção

Com o app 0.10.4 em primeiro plano, o socket local estava vinculado à porta UDP 39710 e o sistema mostrava `MulticastLock` ativo. O agente do PC informou que anunciava em `239.255.42.99:39710`, TTL 1, mas o app manteve “Nenhum agente detectado” e não registrou agente descoberto. Um snapshot de estatísticas do Wi‑Fi retornou `ipv4RxMulticast=0`.

Esse resultado não localiza a causa: não foi feita captura independente de pacotes na interface Ethernet/WLAN, e o estado de foco/tela não foi registrado durante toda a janela. O dado sugere verificar escolha de interface e encaminhamento multicast do ponto de acesso, mas não comprova bloqueio de rede.

## Build e tentativa dinâmica

- `:app:assembleDebug` passou.
- `adb install -r app/build/outputs/apk/debug/app-debug.apk` retornou `Success`; o aparelho reportou `versionName=0.10.5`, `versionCode=33`.
- APK debug SHA-256 `FF7513A90FF816B8EC73419CFC4ECFC3B6FF85FDA9ADCA723864BBDD3250FB57`, 24.937.023 bytes.
- Antes de conseguir repetir o anúncio após a correção, o NX809J entrou em `Dozing` com `mDreamingLockscreen=true` e `NotificationShade` em foco. Nesse estado o receptor não manteve socket/lock. Nenhum desbloqueio foi tentado.
- Não se conectou a entrada SRT, não houve fluxo sintético de mídia e a EMEET S600L não participou.

## Estado e próximo passo

A seleção explícita da interface está compilada e instalada, mas ainda não foi validada em runtime. Repetir com o NX809J desbloqueado, Activity visível e tela acordada; confirmar no log `pc_discovery_listening interface=...`, enviar anúncio do `pc_agent.ps1`, observar `pc_discovery_found` e a expiração após 5 s. Se o primeiro datagrama não chegar, coletar contadores/captura UDP nos dois lados para separar sender, rota do AP e receptor. Não marcar uma tarefa do plano antes de essa evidência existir; total permanece 10/87.
