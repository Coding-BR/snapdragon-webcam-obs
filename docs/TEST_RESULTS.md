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
- **Limitação registrada na época** — Ainda não havia implementação nem evidência de rede no fluxo acordado. A webcam S600L não está disponível. O próximo marco continua sendo SPIKE-01 a SPIKE-07 com fonte sintética.

## AND-01 — Remoção da câmera do telefone — 2026-12-02

- Build `:app:assembleDebug` concluído com JDK 21 e Android SDK 36; APK debug 0.2.0 instalado no NX809J / Android 16. SHA-256: `A922E4518ABCE1488CE54B2718532A4632B98757A91D0768DD5022888B40F172`.
- **Verificação do manifesto** — Manifesto mesclado do APK não contém `android.permission.CAMERA` nem `android.hardware.camera.any`. As referências Camera2 e `SurfaceTexture` foram removidas de `app/src`.
- **Resultado** — AND-01 concluído. A inspeção visual da tela final segue pendente porque a tela do telefone está bloqueada; esse ponto não altera a verificação do manifesto.

## M1 — Investigação inicial de transporte SRT — 2026-12-02

- **Ambiente** — NX809J e PC na mesma rede IPv4; endereços locais foram omitidos do registro publicado. Windows classifica Ethernet como perfil **Público**.
- **Ferramentas** — AndroidSrtPlayer upstream compilou com sucesso (APK debug) e foi instalado temporariamente. A cópia de trabalho não faz parte do produto. FFmpeg BtbN LGPL `9.0.2-39-g7adfbe40dc` foi usado localmente; o ZIP teve SHA-256 conferido contra o manifesto Winget.
- **Resultado limitado** — Um SRT listener local no PC aceitou tráfego de teste loopback por cerca de 3,1 s. Nenhum padrão foi confirmado visualmente no REDMAGIC; portanto a recepção pelo telefone e o round-trip ao OBS seguem pendentes.
- **Bloqueio observado** — O Windows tem regras inbound de bloqueio para o executável FFmpeg de teste no perfil Público. Nenhuma regra foi aberta nem o perfil de rede foi alterado. A regra temporária restrita ao IP do telefone e UDP 9998 aguarda autorização do usuário.
- **Limpeza** — O APK da demo foi removido do telefone. Os arquivos de teste permanecem na pasta local ignorada `/tmp/`. A remoção das duas regras inbound `Block` geradas para o executável FFmpeg retornou `Acesso negado` porque o shell não é administrador; as regras continuam bloqueando esse executável, e nenhuma exceção permissiva foi criada.

## AND-02/03 — Protótipo de entrada SRT — 2026-12-02

- **Dependência** — `srtdroid 1.10.1` não compila com `compileSdk 36` porque exige API 37. Fixada provisoriamente a versão `1.9.5`, mantendo o build no SDK 36 e no NX809J/API 36.
- **Build** — `:app:assembleDebug` concluiu com AGP 8.13.2, Kotlin 2.2.20, JDK 21 e Android SDK 36. APK 0.2.0, SHA-256 `3730875FB31ABCF0151C483649ADB1757975DF2F9E3DFC11743AD8690A78C726`.
- **Instalação** — `adb install -r` retornou `Success`; o pacote `com.codingbr.snapdragonweblab` instalou e `MainActivity` apareceu como atividade retomada no NX809J (API 36). A consulta de logcat não encontrou exceção fatal do pacote durante a amostragem.
- **Manifesto** — Contém `INTERNET`; não contém permissão `CAMERA` nem requisito de câmera.
- **Inspeção de tela** — Captura e hierarquia mostraram `NotificationShade`/tela de bloqueio (`mDreamingLockscreen=true`), não a interface do app. Não foi tentado desbloquear o aparelho; inspeção visual fica pendente.
- **Limite da evidência** — Nenhum datagrama/fluxo SRT foi recebido pelo telefone e nenhuma imagem retornou ao OBS. Não houve alteração de firewall. O backend e a dependência continuam candidatos; M1, AND-02 e AND-03 permanecem desmarcados até o teste de rede e vídeo.

## SPIKE-01 — Fonte sintética reproduzível — 2026-12-02

- **Fonte** — Adicionado `tools/synthetic_srt_source.ps1`: `testsrc2` com contador de quadros, tom senoidal de 997 Hz, saída H.264/AAC em MPEG-TS, endereço de bind RFC1918/loopback validado. Ele abre listener SRT para o modo caller do Android e não altera o firewall.
- **Ensaio local** — FFmpeg n9.0.2-39-g7adfbe40dc (build Win64 LGPL), 640×360 a 30 FPS, 5 s. `ffprobe` contou 150 quadros H.264 Main a 30/1 e AAC-LC estéreo a 48 kHz; o clip foi decodificado integralmente. SHA-256 do artefato temporário: `E8D42CAEFB3EBFFE8DE5EF040CE4DFAF601A2D2741797A21E3FD4B670C8F9871`.
- **SRT loopback** — O script abriu listener em 127.0.0.1:19998; dois clientes FFmpeg caller conectaram em sequência, decodificaram H.264 640×360/30 e AAC 48 kHz estéreo e terminaram com exit code 0. Depois da primeira desconexão, o listener reiniciou automaticamente e aceitou o segundo cliente. Em um ensaio separado, o gerador caller conectou a um listener FFmpeg local; o receptor terminou com exit code 0 após decodificar os dois fluxos. O transmissor registra I/O error quando o receptor encerra, e seu wrapper reabre a conexão.
- **Limite da evidência** — O artefato e o loopback validam geração/codificação e SRT local no PC, não a travessia Wi-Fi/Ethernet, o decoder Android ou a saída OBS. O fluxo pelo NX809J continua pendente em SPIKE-02 a SPIKE-07.

## AND-03 — SRT caller/listener no Android — 2026-12-02

- **Implementação** — `SrtDataSource` agora aceita uma conexão caller ou abre um listener SRT de um cliente via `srtdroid` 1.9.5. A tela valida URLs locais e indica o papel selecionado. O gerador sintético do PC também pode atuar como caller para o IP local do telefone.
- **Build** — `:app:assembleDebug` concluiu com Android SDK 36. O protocolo ainda não foi selecionado; os dois papéis são candidatos para M1.
- **Instalação** — APK 0.3.0 (`versionCode=3`) instalado no NX809J/API 36 com `adb install -r` (`Success`). `MainActivity` foi iniciada e consta como resumed; o foco continua no bloqueio do sistema (`NotificationShade`, `mDreamingLockscreen=true`). SHA-256: `2DCDE045CE5DA362FA062DAEF6F92DDD0835678481B469D87FF8DBE8B06FE113`.
- **Manifesto** — Inclui `INTERNET`; não inclui `CAMERA`, hardware de câmera nem `ACCESS_LOCAL_NETWORK`.
- **Limite da evidência** — A API compila e instala, mas não há teste SRT real no NX809J, inspeção visual dos botões, decodificação pelo Media3 no aparelho ou retorno ao OBS. AND-02 e AND-03 permanecem pendentes.

## Pesquisa de saída Android → OBS — 2026-12-02

- **StreamPack** — A documentação oficial descreve streamers SRT e fontes de vídeo customizadas por `Surface`; informa que uma fonte customizada de vídeo por `ByteBuffer` não é utilizável em streamer. Isso faz do StreamPack um candidato para enviar a textura EGL/GLES processada ao encoder e ao OBS, sem provar compatibilidade com este app. Fontes: [StreamPack: custom sources](https://thibaultbee.github.io/StreamPack/use_cases/CustomSources/) e [StreamPack: streamers](https://thibaultbee.github.io/StreamPack/advanced/Streamers/).
- **RootEncoder** — O mantenedor respondeu que a biblioteca suporta somente envio SRT, sem modo listener ou recepção/playback; portanto não substitui o receptor `srtdroid` na perna PC → Android. Fonte: [discussão oficial do mantenedor](https://github.com/pedroSG94/RootEncoder/discussions/1979).
- **Decisão inicial** — `srtdroid 1.9.5` e StreamPack foram avaliados como candidatos separados de entrada e saída. O follow-up BUILD-01 abaixo atualiza as versões e comprova somente a compatibilidade de dependências no build; o emissor e o teste OBS seguem pendentes.

## BUILD-01 — Compatibilidade do SDK de transmissão — 2026-12-02

- **Toolchain** — Gradle 9.4.1, AGP 9.2.1, Kotlin 2.4.10, JDK 21 e Android SDK 37. O SDK 37 foi instalado pelo Gradle a partir do repositório oficial do Android.
- **Dependências** — `srtdroid-core 1.10.1`, StreamPack `streampack-core 3.2.1` e `streampack-srt 3.2.1`. A primeira compilação mostrou incompatibilidade de metadados Kotlin: o compilador 2.2.10 não lia os artefatos Kotlin 2.4.10. O build foi corrigido alinhando KGP a 2.4.10, a mesma versão do tag StreamPack 3.2.1.
- **Build final** — `:app:assembleDebug` passou. O APK foi filtrado para `arm64-v8a`, a ABI reportada pelo NX809J; tamanho 24.576.387 bytes. SHA-256: `B4CD538B328697E60112A5B7500F3047F3F7846C71925934E929EF6921A555B5`.
- **Manifesto empacotado** — `INTERNET`, `ACCESS_NETWORK_STATE` e `WAKE_LOCK`; sem `CAMERA` e sem requisito de hardware de câmera.
- **Limite da evidência naquele marco** — O APK BUILD-01 ainda não tinha sido instalado, e a saída não estava ligada ao decoder. A implementação e a instalação foram registradas depois em BUILD-02; isso não conclui SPIKE-03/04/05 nem AND-02/03/06/07/08.

## BUILD-02 — Compositor EGL e retorno SRT ligado no app — 2026-12-02

- **Implementação** — `MainActivity` encaminha a superfície de decodificação Media3 à `EglFrameBridge`; o compositor desenha o quadro OES por shader de identidade para prévia e para a superfície de entrada do encoder. `StreamPackSurfaceSource` fornece essa superfície ao `VideoOnlySingleStreamer`; a saída SRT é caller, vídeo H.264 configurado a 30 FPS e 1,5 Mbps. O app silencia o áudio recebido e mantém o áudio no PC/OBS. Buffers de geometria/textura são reutilizados e o timestamp é aplicado apenas à saída do encoder.
- **Build** — `:app:assembleDebug` passou com Gradle 9.4.1, AGP 9.2.1, Kotlin 2.4.10, JDK 21 e SDK 37. APK debug 0.4.0, `versionCode=4`, 24.660.403 bytes. SHA-256: `3304251374F1E478D864DE9B6DA66B4F131F4B6EF4C369933B97295F707B6070`.
- **Manifesto e ABI** — Inclui `INTERNET`, `ACCESS_NETWORK_STATE` e `WAKE_LOCK`; não contém permissão `CAMERA` nem requisito de câmera. O APK contém `lib/arm64-v8a/libsrtdroid.so`, alinhado ao NX809J.
- **Instalação/início** — `adb install -r` retornou `Success`; o pacote informou `lastUpdateTime=2026-12-02 04:31:33`, e `MainActivity` apareceu como `ResumedActivity` com processo ativo. A consulta do foco mostrou `NotificationShade` e `mDreamingLockscreen=true`; não houve tentativa de desbloquear. A amostra de logcat após o início não mostrou `FATAL EXCEPTION`, `AndroidRuntime`, `EGL_BAD_*` ou linhas de erro do pacote.
- **Limite da evidência** — O telefone estava bloqueado, nenhum fluxo SRT sintético foi iniciado entre PC e telefone e o OBS não foi inspecionado. Portanto não há prova de quadro recebido, Surface do encoder em funcionamento, conexão SRT de saída, latência, áudio, reconexão ou imagem visível. BUILD-02 registra integração compilada e instalada, não conclusão de SPIKE-03/04/05 ou AND-02/03/06/07/08. O total verificado permanece **5/87 tarefas concluídas**.

## SPIKE-01 — Reteste da fonte sintética — 2026-12-02

- **Ambiente** — FFmpeg 9.1 full build do Gyan, instalado pelo WinGet e conferido pelo hash do manifesto; inclui `libx264`, SRT e `drawtext`, mas não `libopenh264`. OBS Studio 33.0.1 já estava instalado. Não foram adicionadas regras ao Firewall.
- **Correção do gerador** — `tools/synthetic_srt_source.ps1` agora detecta SRT e `drawtext`, prefere `libopenh264` e usa `libx264` ultrafast/zerolatency como fallback; ambos emitem H.264 e o fluxo mantém AAC 48 kHz estéreo. Foi adicionado limite opcional de duração para ensaios.
- **Loopback SRT** — O listener em `127.0.0.1:29998` gerou H.264 1280×720/30 FPS e AAC-LC 48 kHz. Em uma sessão, um caller decodificou 59 quadros em 2 s e terminou com exit code 0. Em um segundo ensaio de reconexão, dois callers sucessivos decodificaram 29 quadros cada em 1 s, ambos com exit code 0; o listener reabriu após a desconexão do primeiro. Depois da desconexão final, o FFmpeg registrou I/O error e o script terminou ao alcançar o limite de reinícios configurado.
- **Limite da evidência** — Este reteste valida a geração/decodificação SRT por loopback no PC e o fallback de encoder. Não valida rede Wi-Fi, receiver Android, encoding EGL/StreamPack no telefone nem OBS. Não marca nova tarefa; M1 permanece **1/7** e o total permanece **5/87**.

## WIN-01/WIN-06 — CLI do agente e fonte sintética — 2026-12-02

- **Implementação** — `tools/pc_agent.ps1` oferece `doctor`, enumeração DirectShow (`devices`), consulta de formatos (`formats`), fonte sintética (`synthetic`) e captura DirectShow selecionada (`camera`). Executa localmente em PowerShell, expõe estado/logs no terminal, termina com `Ctrl+C` ou duração opcional e nunca altera regras do Firewall. Vídeo de entrada usa MPEG-TS/H.264 por SRT caller; áudio permanece no PC/OBS no desenho atual.
- **Ambiente** — Windows, FFmpeg Gyan 9.1 Full, SRT e `libx264`. A enumeração encontrou somente `OBS Virtual Camera` e `Microphone Array (AMD Audio Device)`; a EMEET S600L não está conectada. Nenhuma fonte foi aberta durante a enumeração.
- **Verificações** — Parser PowerShell sem erros; `doctor` confirmou SRT e `libx264` em PowerShell 7 e no Windows PowerShell 5.1; `devices` listou as fontes disponíveis. Teste local com fonte sintética 640×360/30, duração de 4 s, SRT loopback em `127.0.0.1:32147`: transmissor e receptor FFmpeg terminaram com exit code 0; o transmissor reportou 119 quadros e o receptor decodificou o fluxo por 3 s.
- **Itens concluídos** — WIN-01 (formato CLI, início/parada e estado documentados) e WIN-06 (fonte sintética sob o mesmo contrato SRT/MPEG-TS/H.264). Commit da implementação já enviado a `origin/main`: `ea3984a6b585d16d1889444cd2b4e423d2d0dd08`.
- **Limites** — Não houve tráfego pelo NX809J, captura da S600L, negociação UVC, timestamps por quadro da câmera, áudio UAC nem retorno ao OBS. WIN-02 a WIN-05 e WIN-07 a WIN-09 continuam pendentes; M1 permanece **1/7**. O total passa a **7/87**.

## WIN-02 — Identificador local de câmera (parcial) — 2026-12-02

- **Implementação** — O agente calcula um ID curto por SHA-256 do moniker DirectShow, lista somente esse ID e o nome amigável e aceita `-DeviceId` para consultar formatos ou selecionar a captura. O moniker bruto é removido das mensagens de diagnóstico. Commit enviado: `a74897d8e76900af2bdd7969939c683c848bc263`.
- **Verificação** — No Windows PowerShell 5.1 e PowerShell 7, duas enumerações consecutivas da `OBS Virtual Camera` retornaram o mesmo ID local; a saída não continha o moniker bruto. A seleção por ID alcançou a consulta DirectShow de formatos. Ela falhou porque essa câmera virtual não expõe um pino de vídeo capturável; o agente reportou erro e confirmou que nenhum fluxo foi iniciado. O teste SRT sintético de 640×360/30 foi repetido depois da alteração: transmissor e receptor loopback terminaram com exit code 0, com 119 quadros enviados.
- **Limite** — O computador não tem a EMEET S600L conectada. A estabilidade do ID foi exercitada numa câmera virtual, não numa UVC física; enumeração UVC, negociação de formatos e captura da S600L permanecem sem prova. WIN-02 fica aberto; progresso geral **7/87**.

## SPIKE-02/05 — Comparação documental de transporte — 2026-12-02

- **Fontes primárias** — [guia SRT do OBS](https://obsproject.com/kb/srt-protocol-streaming-guide), [guia WHIP do OBS](https://obsproject.com/kb/whip-streaming-guide), [protocolos de publicação/leitura do MediaMTX](https://github.com/bluenviron/mediamtx/blob/main/docs/2-features/03-publish-and-read.md), [srtdroid](https://github.com/ThibaultBee/srtdroid) e [permissão de rede local Android](https://developer.android.com/privacy-and-security/local-network-permission).
- **Conclusão provisória** — SRT direto tem menor custo de integração para a topologia PC → srtdroid → EGL/StreamPack → OBS Media Source. WHIP no OBS é uma saída para endpoint WebRTC, então uma rota WebRTC bidirecional precisaria de sinalização e receptor ou relay compatível no PC/OBS. MediaMTX suporta SRT e WebRTC, mas adiciona serviço e configuração local.
- **Compatibilidade futura Android** — O projeto hoje usa `targetSdk 35`. A permissão `ACCESS_LOCAL_NETWORK` deve ser integrada quando o target subir para 37 ou mais; a orientação atual do Android não recomenda solicitá-la antes desse target.
- **Limite** — Revisão documental apenas. Nenhum teste de WebRTC, rede no telefone, latência, uso de CPU, cópias, reconexão ou sincronismo A/V foi executado. SPIKE-02, SPIKE-05 e SPIKE-07 continuam abertos; o total permanece **7/87**.

## WIN-06 / M1 — Reteste SRT pela LAN e correção da latência — 2026-12-02

- **Ajuste no agente** — O parâmetro local `-LatencyMilliseconds` é convertido para microssegundos na URL SRT do FFmpeg (`120 ms` → `120000`). A auditoria posterior da fonte `srtdroid 1.10.1` confirmou que o valor de URL no Android também é lido em microssegundos e convertido para milissegundos antes da opção nativa. Referências: [opções do protocolo SRT no FFmpeg](https://ffmpeg.org/ffmpeg-protocols.html), [SrtUrl do srtdroid 1.10.1](https://github.com/ThibaultBee/srtdroid/blob/1.10.1/srtdroid-core/src/main/java/io/github/thibaultbee/srtdroid/core/models/SrtUrl.kt) e [opções de socket da biblioteca SRT](https://github.com/Haivision/srt/blob/master/docs/API/API-socket-options.md).
- **Build e instalação** — `:app:assembleDebug` passou; APK debug ARM64 0.5.0 (`versionCode=5`), SHA-256 `958DB2B494B5C5987114FAC0479911CC70D6E4218E97B410D73683598BBCFFCA`. `adb install -r` instalou no NX809J/API 36. A atividade está retomada, mas `NotificationShade`/tela de bloqueio continua em primeiro plano; a interface não foi inspecionada.
- **Sonda de rede** — O app mantém um socket UDP em `:9998`. Marcadores de teste enviados do PC por TCP e UDP chegaram ao telefone. Isso confirma alcance básico entre os dispositivos, mas não valida SRT, vídeo ou o OBS.
- **Falha SRT** — O PC tentou abrir o fluxo sintético como caller para o telefone. A primeira tentativa usou `latency=120` na URL do FFmpeg (120 microssegundos); a segunda usou o valor corrigido para 120000 microssegundos (120 ms). Ambas terminaram com `I/O error`; não houve confirmação do handshake nem quadro decodificado. A inclusão temporária do app na lista Doze não resolveu e foi removida ao terminar a tentativa.
- **Limites e segurança operacional** — Nenhuma regra ou perfil do Firewall foi alterado; não foi aberta a interface de câmera nem contornado o bloqueio do telefone. Não há evidência de quadro no decoder/EGL, H.264 de saída, imagem no OBS, latência ou áudio.
- **Progresso** — O ajuste e o build não concluem um critério M1. `SPIKE-02`–`SPIKE-07`, `AND-02/03/06/07/08` e `OBS-01/02` continuam abertos. O total permanece **7/87**; o próximo passo é diagnosticar o handshake SRT com logs dos dois lados e depois completar o round-trip sintético.

## Correção de unidade no URI SRT Android — 2026-12-02

- **Origem da correção** — Inspeção do `srtdroid-core 1.10.1-sources.jar` obtido do Maven Central mostrou que `SrtUrl` lê `latency` como microssegundos, calcula `latencyInUs / 1000` e só então aplica `SockOpt.LATENCY`. Portanto `latency=120000` representa 120 ms; `latency=120` é truncado para 0 ms. A afirmação anterior de que a URL Android aceitava milissegundos estava errada.
- **Alcance** — O último teste do PC usou corretamente `latency=120000`; o endpoint Android usado naquela tentativa omitia o parâmetro, deixando o default nativo. Logo, a unidade errada nos exemplos podia causar testes futuros mal configurados, mas não explica sozinha a falha já observada.
- **Correções aplicadas** — Atualizados os exemplos de README e o hint da tela para `latency=120000`; o gerador sintético agora imprime o URI Android também em microssegundos e declara `transtype=live`. O próximo reteste deve passar esse mesmo valor explicitamente no listener Android, capturar logs das etapas bind/listen/accept e conferir se a conexão é aceita.

## M1 — SRT sintético PC → NX809J — 2026-12-02

- **Configuração** — PC Windows com FFmpeg 9.1 full (`libx264`, SRT e `drawtext`), NX809J/API 36 com APK debug 0.7.0 (`versionCode=7`, `srtdroid 1.10.1`). A webcam física não foi usada; o telefone ficou desbloqueado durante o ensaio. Não foram alteradas regras do Firewall nem usados dados da câmera interna.
- **Build diagnóstico** — `:app:assembleDebug` passou; APK 0.7.0 ARM64 foi reinstalado com `adb install -r` (`Success`). SHA-256: `FCAF4D7E6C5B09A34F17891A1D2A57C20F348B4B13817336025ABFB21EAC4104`. O build acrescenta telemetria debug de estado Media3, resolução e quadros renderizados pelo EGL; essa telemetria ainda não foi exercitada após a instalação.
- **Correção de configuração Android** — A leitura de `SrtUrl` em `srtdroid 1.10.1` tem `enableMessageApi=false` como padrão, enquanto o modo FFmpeg `transtype=live` usa API de mensagens. O app agora normaliza a entrada para `LIVE`/`MESSAGEAPI=true`; exemplos e geradores explicitam `transtype=live&messageapi=1`. Referência: [SRT API](https://github.com/Haivision/srt/blob/master/docs/API/API.md) e [opções SRT do FFmpeg](https://ffmpeg.org/ffmpeg-protocols.html).
- **Resultado de rede** — O handshake SRT foi aceito (versão 5); o callback recebeu o peer local, o socket foi aceito e a primeira mensagem MPEG-TS tinha 1316 bytes. Um ensaio FFmpeg de 20 s enviou 600 quadros sintéticos a 30 fps. A interface do app mudou para “Recebendo vídeo do PC”. A conexão foi encerrada quando o emissor parou e o app voltou a abrir o listener.
- **Pendência de vídeo** — A prévia observada permaneceu preta. Antes desta alteração, os logs não registravam o estado Media3, `VideoSize` nem quadros EGL; a nova instrumentação local grava esses eventos em `files/srt_diagnostics.log` somente no build debug. Este resultado prova handshake e transporte de pacotes, não prova decoder, quadro renderizado, encoder Android ou visualização no OBS. Áudio, reconexão sustentada, FPS recebido e latência permanecem por medir.
- **Loopback do telefone** — O teste interno SRT `LIVE` completou handshake e envio, mas a operação de recepção falhou com `Incorrect use of Message API`; o perfil `FILE`/message API passou. A divergência entre o loopback e a conexão LAN aceita continua aberta e exige reteste com a nova telemetria. O loopback não substitui o ensaio PC → telefone.
- **Progresso** — Nenhum critério de M1 foi fechado por este ensaio parcial: ainda falta comprovar quadros decodificados e o caminho de retorno ao OBS. Total permanece **7/87**. A S600L continua pendente para validação física.

## Reteste M1 — telemetria de vídeo e EGL — 2026-12-02

- **Configuração** — NX809J/API 36 com Snapdragon Webcam Lab 0.7.0 (`versionCode=7`), desbloqueado; FFmpeg 9.1 full no PC; entrada SRT como `listener`, `transtype=live`, Message API habilitada, latência configurada em 120 ms. A fonte foi sintética, 1280×720/30 fps, com duração limitada a 20 s. Sem captura de tela, sem câmera interna e sem alterações no Firewall.
- **Transporte e decoder** — Handshake SRT recebido (versão 5), conexão aceita e primeiro pacote MPEG-TS de 1316 bytes. Media3 reportou `input_video_size=1280x720`, `player_state value=3` e `player_is_playing value=true` durante a reprodução.
- **Quadros/EGL** — O log privado `files/srt_diagnostics.log` registrou contagens de quadros 1, 60, 120, 180, 240, 300, 360, 420, 480 e 540, com tamanho 1280×720 após a configuração inicial. Não apareceu evento `egl_error` nem `player_error` durante o fluxo. Isso confirma quadros chegando à ponte `SurfaceTexture` e a execução do caminho EGL sem exceção registrada; a visibilidade da imagem na tela não foi verificada visualmente.
- **Encerramento** — O emissor completou 600 quadros em 20,00 s e terminou normalmente. O app detectou o socket encerrado e voltou a escutar na porta 38627. Esse reinício do listener após o término normal do emissor não comprova recuperação de queda de rede nem reconexão com o mesmo emissor.
- **Limites e progresso** — Este reteste reduz a incerteza da entrada e do decoder, mas não prova encode H.264 Android, envio de retorno, exibição no OBS, sincronismo A/V, FPS medido no aparelho ou latência. Nenhuma tarefa adicional foi marcada; o total permanece **7/87**, e M1 continua aberto até demonstrar o fluxo Android → PC/OBS e os demais critérios do marco. Ver [PROJECT_PLAN.md](PROJECT_PLAN.md).

## Android 0.8.0 — instrumentação de saída — 2026-12-02

- **Alterações** — Corrigida a URL de exemplo do retorno Android para usar `mode=caller`, como exige o receptor SRT listener no PC. O app agora observa `isOpenFlow`, `isStreamingFlow` e `throwableFlow` do StreamPack. O EGL conta separadamente quadros decodificados e quadros submetidos com sucesso à superfície de preview e à superfície do encoder, após `eglSwapBuffers`; essas contagens não substituem confirmação de pacotes no PC.
- **Build e instalação** — `:app:assembleDebug` passou para `versionName=0.8.0`, `versionCode=8`; SHA-256 do APK: `16E6F2979FE3C4EB08567ABF0759FB22EDFDFABD9B42BB428D3156C158FAACE3`. `adb install -r` retornou `Success`; `dumpsys package` confirmou versão 0.8.0 no NX809J/API 36.
- **Limite** — A execução do retorno Android → PC/OBS ainda não foi testada. O build e a instalação não comprovam que o encoder transmite ou que o receptor recebe quadros. Nenhuma tarefa do checklist foi marcada; o total permanece **7/87**.

## Android 0.8.1 — controle de ida e volta via ADB — 2026-12-02

- **Alterações** — No build debug, `ACTION_DEBUG_CONNECT` aceita `debug_input_endpoint` e `debug_output_endpoint`. O primeiro configura o receiver PC → telefone; quando Media3 está reproduzindo e conhece a dimensão do vídeo, o app inicia o encoder/retorno automaticamente. A ação não é habilitada em APK release.
- **Build e instalação** — `:app:assembleDebug` passou; `adb install -r` retornou `Success`; `dumpsys package` confirmou `versionName=0.8.1`, `versionCode=9` no NX809J/API 36. SHA-256: `25DA7C49C5A6B101FB99DA1CD0290240072446059CAFA2AFF3431D1CB9BF803E`.
- **Comando de ensaio** — Com o telefone desbloqueado, o listener de retorno do PC ativo e a fonte sintética preparada, iniciar com `adb shell am start -n com.codingbr.snapdragonweblab/.MainActivity -a com.codingbr.snapdragonweblab.DEBUG_CONNECT --es debug_input_endpoint 'srt://IP_DO_TELEFONE:38627?mode=listener' --es debug_output_endpoint 'srt://IP_DO_PC:38628?mode=caller'`.
- **Limite e progresso** — A nova automação ainda não foi exercitada em rede. Nenhum pacote de retorno ou quadro recebido pelo PC foi confirmado; nenhuma tarefa foi marcada e o progresso segue **7/87**.


## Android 0.8.2 — orientação e retorno H.264 SRT — 2026-12-02

- **Build/instalação** — `:app:assembleDebug` passou; APK debug `versionName=0.8.2`, `versionCode=10` instalado no NX809J/API 36. SHA-256: `D60BD93A0FD25594E3825EDBBD32626A662A7BE1B4F853EB310AD98B03D62AA3`.
- **Correção** — O StreamPack `3.2.1` ajustava a dimensão à orientação natural retrato do NX809J quando recebia `ROTATION_0` fixo. O app agora deriva `defaultRotation` do aspecto do quadro recebido e da orientação natural do aparelho, registrando o valor em `srt_diagnostics.log`.
- **Ensaio paisagem** — FFmpeg 9.1 enviou fonte sintética H.264/AAC 1280×720 a 30 FPS por 15 s. O NX809J registrou `source_portrait=false`, `device_natural_portrait=true`, `targetRotation=1`; `MediaMetrics` identificou `c2.qti.avc.encoder`, `hardware=1`, 1280×720, 384 quadros codificados. O receptor SRT FFmpeg foi limitado a 12 s e decodificou 361 quadros H.264 1280×720 com `-noautorotate`.
- **Ensaio retrato** — Fonte sintética 720×1280 a 30 FPS por 10 s. O app registrou `source_portrait=true`, `device_natural_portrait=true`, `targetRotation=0`; `MediaMetrics` identificou o mesmo encoder de hardware, 720×1280, 264 quadros codificados. O receptor limitado a 8 s decodificou 241 quadros H.264 720×1280 com `-noautorotate`.
- **Ambiente/limites** — NX809J desbloqueado e app em primeiro plano; PC e telefone na mesma LAN. Não foram alteradas regras do Firewall nem usada webcam física ou câmera interna. A configuração temporária de manter a tela acordada foi restaurada ao final (`mStayOn=false`). Não foi feita captura de tela. A imagem na cena OBS, prévia visual, áudio de retorno, latência ponta a ponta, estabilidade prolongada e reconexão após queda continuam sem validação.
- **Progresso** — Evidência suficiente para concluir somente `SPIKE-03` (shader de identidade e codificação H.264 por hardware demonstrados até receptor PC). M1 fica em **2/7** e o total em **8/87**; `SPIKE-04/05/06/07` e os itens de integração ainda permanecem abertos.

- **Artefato** — [resumo sanitizado da evidência](evidence/android_0.8.2_roundtrip_summary.md).

## SRT Android → OBS — sonda inicial parcial — 2026-12-02

Esta primeira sonda foi sucedida pelo ensaio sustentado documentado mais abaixo; as observações seguintes são preservadas como histórico do diagnóstico.

- **Configuração** — NX809J com Snapdragon Webcam Lab 0.8.2, OBS Studio 33.0.3 e FFmpeg 9.1. Uma fonte sintética H.264/AAC 1280×720 a 30 FPS enviou SRT ao Android (`38827`); o app iniciou a saída SRT para uma fonte `ffmpeg_source` temporária do OBS (`38828`).
- **Observado** — O OBS informou `videoActive=true` e `videoShowing=true` para a fonte temporária. Esses campos descrevem o estado/visibilidade da fonte, não contam quadros decodificados. Na amostra, as estatísticas globais do OBS mostraram cerca de 30 FPS e zero quadros descartados na saída; o contador global de quadros de renderização descartados era 26. A telemetria local do Android registrou entrada/saída de quadros 1280×720, `output_open=true` e `output_streaming=true` no início.
- **Limite** — A cena/fonte OBS foi removida deliberadamente pela rotina de limpeza antes de a fonte sintética de 18 s terminar; cerca de 2,5 s depois, a telemetria Android registrou `output_open=false` e `output_streaming=false`. Isso coincide com o encerramento induzido pelo teste, não demonstra uma queda espontânea. Durante a janela de saída, 480 quadros foram decodificados e submetidos à superfície do encoder. Não foi gravada uma saída OBS para contar quadros decodificados; os indicadores `videoActive`/`videoShowing` não substituem essa medição. O ensaio não manteve a fonte OBS ativa durante os 18 s nem confirmou resolução diretamente no OBS, timestamps ponta a ponta, áudio ou recuperação após uma queda provocada. Nenhuma tela foi capturada.
- **Limpeza** — A fonte/cena temporária foi removida e a cena anterior restaurada. O OBS voltou à configuração original (WebSocket desligado, autenticação mantida, porta 4455); `stay-on` USB foi desativado. Nenhuma regra de firewall foi alterada.
- **Progresso** — `SPIKE-04` continua pendente. M1 permanece em **2/7** e o total em **8/87**; falta manter a cena OBS ativa durante o fluxo completo e medir resolução, timestamps, recuperação e áudio.
- **Artefato** — [registro sanitizado da sonda SRT no OBS](evidence/android_obs_srt_probe_2026-12-02.md).

## Android 0.8.3 — comandos para Activity em primeiro plano — 2026-12-02

- **Alteração** — `MainActivity.onNewIntent` passa a tratar `ACTION_DEBUG_CONNECT` e `ACTION_DEBUG_SRT_LOOPBACK` quando o Android entrega a ação à Activity que já está aberta. A nova sessão encerra a anterior, aplica os dois endpoints recebidos e permite iniciar novamente a saída de depuração sem `force-stop`.
- **Build/instalação** — `:app:assembleDebug` passou; `adb install -r` retornou `Success`; o NX809J/API 36 informou `versionName=0.8.3`, `versionCode=11`. SHA-256: `E04C65FB6BDFE6ED97E541EEEBD1372C782CD70631E91F3FF630723D8B1AB029`.
- **Limite** — O aparelho voltou ao estado de suspensão após a instalação; o reenvio do intent e o round-trip OBS com a cena mantida ativa ainda aguardam confirmação dinâmica. Nenhum item do plano foi marcado por esta alteração; o progresso continua **8/87**.

## Ensaio sustentado no OBS e verificações Android 0.8.5 — 2026-12-02

- **Fluxo de vídeo** — Foi repetido o fluxo sintético PC → NX809J → OBS com a fonte e a cena OBS mantidas durante os 18 s do emissor. No OBS 33.0.3, `ffprobe` identificou saída H.264 1280×720/30, 733 quadros e 24,433 s de gravação (incluindo a janela ao redor da fonte). Hashes de 24 quadros amostrados a cada segundo encontraram 19 amostras distintas. A API reportou `videoActive=true`/`videoShowing=true`; estatísticas globais indicaram cerca de 30 FPS e zero quadros descartados na saída. O arquivo temporário foi removido após análise de metadados e hashes.
- **Android durante o fluxo** — A telemetria da sessão sustentada registrou entrada 1280×720, saída SRT aberta/streaming e 480 submissões à superfície do encoder. A saída fechou após o emissor encerrar normalmente. Esse encerramento não é tratado como falha de transporte.
- **Android 0.8.5 (`versionCode=13`)** — `:app:assembleDebug` passou e `adb install -r` retornou `Success`; `dumpsys package` confirmou a versão no NX809J/API 36. SHA-256 do APK: `CB45F123D96C16073D0456BF2F5AB4D426BECD58FF56BBEC6706F992B376BB71`. `singleTop` e `onNewIntent` foram verificados: o comando chegou à Activity existente, com um único `ActivityRecord`. O teste local `FILE`/buffer API completou duas rodadas de 12 bytes. Em `LIVE`/Message API, a sonda local falhou no recebimento com `Incorrect use of Message API`; trocar o diagnóstico para `FILE`/buffer API torna seu escopo explícito, mas não afirma que a Message API local foi corrigida nem altera o fluxo de produção.
- **Limites e progresso** — Nenhuma tela foi capturada; não houve webcam física nem regra de Firewall alterada. O vídeo sintético variável chegou à gravação OBS, mas não foram medidos timestamps correlacionados/latência ponta a ponta, recuperação após queda ou sincronismo de áudio. Portanto `SPIKE-04` segue aberto, M1 permanece em **2/7** e o total em **8/87**. A EMEET S600L aguarda validação física.
- **Evidência** — [registro sanitizado do ensaio sustentado](evidence/android_obs_srt_probe_2026-12-02.md).

## Reteste PC → NX809J → OBS com Android 0.8.5 — 2026-12-02

- **Configuração** — NX809J/API 36 com Snapdragon Webcam Lab debug 0.8.5 (`versionCode=13`), OBS 33.0.3 e FFmpeg Gyan 9.1. A cena isolada `NX809J SRT Test` continha somente a Media Source em modo SRT listener na porta 38828. A webcam não foi usada.
- **Tentativa inicial** — A porta 38827 ficou em estado de listener no Android, mas o caller FFmpeg terminou com `I/O error` sem handshake. A causa não foi isolada. O reteste na porta 38627, usada nos ensaios anteriores, conectou sem alterar o Firewall.
- **PC → Android** — `tools/pc_agent.ps1 -Mode synthetic` gerou `testsrc2` H.264/MPEG-TS 1280×720 a 30 FPS por 18 s. O FFmpeg encerrou normalmente com 539 quadros enviados (18,00 s).
- **Android** — O diagnóstico registrou handshake SRT versão 5, listener aceito, primeiro pacote MPEG-TS de 1316 bytes e entrada 1280×720. Os contadores chegaram a 480 quadros decodificados e 480 submetidos à superfície do encoder; `output_open=true` e `output_streaming=true`. Depois do fim normal do emissor, a entrada fechou e a saída foi interrompida; o app não registrou falha fatal.
- **OBS** — O receptor gravou vídeo H.264 1280×720/30, 1556 quadros em 51,867 s, mais que os 18 s da fonte; 29 dos 52 quadros amostrados a cada segundo tinham hashes distintos. O MP4 também continha uma faixa AAC das entradas globais configuradas no OBS. O arquivo e os dois MP4 temporários de tentativas anteriores foram apagados; nenhum áudio foi escutado ou preservado como evidência.
- **Conclusão e limites** — O reteste confirma o transporte de vídeo sintético pelo app 0.8.5 até a gravação da cena OBS. Não demonstra captura da EMEET S600L, qualidade visual da prévia, latência correlacionada, recuperação após queda, decisão de áudio nem sincronismo A/V. `SPIKE-04` permanece aberto; M1 segue em **2/7** e o total em **8/87**. Nenhuma tela foi capturada e nenhuma regra de Firewall foi alterada.
- **Limpeza** — A gravação OBS foi parada, a cena original foi restaurada e a cena isolada de teste ficou disponível para ensaios futuros. O telefone voltou à suspensão; não houve tentativa de contornar a tela bloqueada.

## Android 0.8.6 — FPS local e liberação da fonte SRT — 2026-12-02

- **Alterações** — `EglFrameBridge` mede a taxa de quadros efetivamente decodificados por janela de 1 s com `SystemClock.elapsedRealtimeNanos()`. A Activity mostra o valor na área de diagnóstico e grava uma amostra local por segundo. O texto continua identificando perdas e latência ponta a ponta como não medidas. Antes de parar ou iniciar uma nova conexão, a Activity agora limpa a playlist Media3 para liberar a fonte SRT anterior.
- **Build/instalação** — `:app:assembleDebug` passou. Kotlin reportou somente avisos já existentes de depreciação para `statusBarColor` e `navigationBarColor`. `adb install -r` retornou `Success`; o pacote confirmou `versionName=0.8.6`, `versionCode=14`, API 36. SHA-256 do APK: `ADE645F168F851666B75339673693485FF640B58486A268397561F715164E922`; tamanho: 24.728.903 bytes.
- **Limite da evidência** — O aparelho voltou a Dozing/NotificationShade após o ensaio anterior. O valor de FPS exibido e a reconexão após limpeza da playlist ainda não foram verificados dinamicamente com a Activity visível. A colisão anterior de listener na mesma porta motivou a mudança; o build e a instalação não provam que a correção resolve o caso em execução. `AND-02`, `AND-09` e `SPIKE-04` permanecem abertos; M1 continua em **2/7** e o total em **8/87**. Nenhuma webcam ou câmera interna foi usada, nenhuma tela foi capturada e nenhuma regra de Firewall foi alterada.

## Revisão da base temporal dos frames — 2026-12-02

- **Verificação** — O código de `EglFrameBridge` obtém `SurfaceTexture.timestamp` e o encaminha ao encoder via `eglPresentationTimeANDROID`; em separado, mede FPS com `SystemClock.elapsedRealtimeNanos()`. A referência Android esclarece que o zero/origem do timestamp de `SurfaceTexture` depende do produtor e que não se deve presumir comparabilidade entre produtores ou execuções. `elapsedRealtimeNanos()` é monotônico desde o boot e inclui deep sleep.
- **Decisão** — Não calcular latência subtraindo esses dois valores. A amostragem de FPS permanece válida, pois usa apenas `elapsedRealtimeNanos()`. Para latência ponta a ponta, registrar ID/timestamp por quadro no PC e correlacionar as etapas no Android e no OBS, após sincronizar ou mapear os relógios e quantificar a incerteza.
- **Referências** — [SurfaceTexture.getTimestamp](https://developer.android.com/reference/android/graphics/SurfaceTexture#getTimestamp()) e [SystemClock.elapsedRealtimeNanos](https://developer.android.com/reference/android/os/SystemClock#elapsedRealtimeNanos()).
- **Progresso** — Esta revisão evita uma métrica incorreta, mas não mede latência nem conclui tarefa do checklist. `SPIKE-04` segue aberto, M1 permanece em **2/7** e o total em **8/87**.

## Android 0.8.8 — reconexão automática das duas pernas SRT — 2026-12-02

- **Alteração** — Após erro/fim da entrada, a Activity agenda até cinco tentativas SRT em 1, 2, 4, 8 e 15 segundos; o contador reinicia quando o vídeo volta. Após erro assíncrono, fechamento do socket ou streamer deixando o estado ativo, aplica a mesma política ao retorno para OBS. Se uma tentativa de retorno ocorrer sem entrada pronta, espera os próximos quadros. **Parar**, destruição da Activity ou URL inválida cancelam/desabilitam as tentativas. A saída usa uma geração de solicitação para não iniciar um streamer obsoleto se o usuário parar durante a abertura.
- **Build/instalação** — `:app:assembleDebug` passou para 0.8.8 (`versionCode=16`); Kotlin reportou somente avisos preexistentes de depreciação das cores status/navigation bar. `adb install -r` retornou `Success` e `dumpsys package` confirmou a versão no NX809J/API 36. SHA-256 do APK: `6C7B5E7B040095A0AD272908105A59AFBBF7546201D0D7FAFD0E67BC4868FBE3`; tamanho: 24.755.039 bytes.
- **Limite** — A recuperação das duas pernas ainda não foi observada em execução, porque o telefone permanece bloqueado no ADB. Nenhuma tarefa do checklist foi marcada. `AND-02`, `AND-09` e `SPIKE-04` seguem abertos; o progresso permanece **8/87**.

## Android 0.8.9 — topologia de entrada e retomada do agente PC — 2026-12-02

- **Causa observada** — Na telemetria do 0.8.8, após o caller PC encerrar, o Media3 abriu outro listener SRT no Android e ficou aguardando dentro de `accept()`. Ao expirar o carregamento, a Activity tentou reconectar enquanto o listener nativo antigo continuava ativo; `listen()` retornou `Another socket is already listening on the same port` em todas as tentativas. O mecanismo interno do Media3 repetia a abertura em paralelo às tentativas da Activity.
- **Correção** — O app agora aceita a topologia PC listener → telefone caller para a entrada. Isso elimina o `accept()` nativo bloqueante no telefone; retries internos do Media3 foram definidos como zero e a política de até cinco tentativas escalonadas fica na Activity. O socket Android fica registrado antes de `connect()` para ser fechado também quando o handshake falha ou é cancelado. A saída continua telefone caller → listener OBS. `pc_agent.ps1` agora oferece `-TransportMode listener`, valida e vincula o IPv4 privado do PC, imprime a URL a usar no app e reabre o listener depois de cada desconexão. A webcam continua ligada somente ao PC.
- **Build/instalação** — `:app:assembleDebug` passou para 0.8.9 (`versionCode=17`); restaram apenas avisos preexistentes depreciação das cores status/navigation bar. `adb install -r` retornou `Success`; `dumpsys package` confirmou 0.8.9 no NX809J/API 36. APK SHA-256 `A367D395ECAF8E987C8415F4B0A9158E95EBAA1865FC1C4264C782CF3A5957C0`, 24.674.773 bytes.
- **Loopback PC** — Com o agente em modo sintético/listener em `127.0.0.1:38642`, dois callers FFmpeg independentes receberam 90 quadros cada em três segundos; ambos terminaram com código 0 e o processo do agente permaneceu vivo, reabrindo o listener entre conexões. Nenhuma webcam foi aberta.
- **Limite** — O APK está instalado, mas na última leitura o NX809J ainda estava em NotificationShade com `mDreamingLockscreen=true`. Portanto o novo caminho telefone caller → PC listener, FPS, reconexão da entrada e retorno OBS permanecem sem verificação dinâmica. Nenhuma tarefa foi marcada; o plano continua **8/87**, M1 **2/7**. Nenhuma tela foi capturada nem regra de firewall alterada.

## Android 0.9.0 — percentis locais do compositor EGL — 2026-12-02

- **Implementação** — Adicionado buffer circular limitado a 256 amostras por estágio e relatório local por janela de aproximadamente um segundo. Mede `updateTexImage` junto com leitura da matriz/timestamp e o tempo de parede das chamadas GL + `eglSwapBuffers` separadamente para encoder e prévia; mostra p50/p95/p99 e grava os valores em `srt_diagnostics.log` no build debug. Não interpreta esses tempos como GPU pura, perda de pacotes ou latência ponta a ponta. O shader de identidade e o caminho de vídeo não mudaram.
- **Build/instalação** — `:app:assembleDebug` passou para 0.9.0 (`versionCode=18`); permanecem apenas os avisos depreciação anteriores das cores de status/navigation bar. `adb install -r` retornou `Success`; `dumpsys package` confirmou 0.9.0 no NX809J/API 36. APK SHA-256 `227B5F93157E2AB3ECA13FFCA0E1844909C08AC0782D2D45332F178A8A34E847`, 24.674.773 bytes.
- **Limite** — A tela voltou a bloquear depois da instalação; a amostragem no compositor e a exibição dos percentis ainda não foram lidas do aparelho. Nenhuma tarefa do checklist foi marcada; o progresso continua **8/87**, M1 **2/7**. Nenhuma tela foi capturada e a webcam física não foi usada.
- **Ferramenta de reteste** — `tools/phone_synthetic_roundtrip.ps1` automatiza o fluxo PC → Android → receptor FFmpeg, exige um único NX809J debug e recusa-se a iniciar se o ADB não confirmar que a tela está desbloqueada. O parser PowerShell passou; o ensaio de guarda foi executado com a tela bloqueada e abortou antes de iniciar processo local ou abrir a Activity. Após uma execução, o script encerra a Activity debug e os processos FFmpeg que iniciou. O fluxo do telefone aguarda o aparelho aberto; logs são temporários e locais.

## Android 0.9.0 — round-trip sintético e tempos EGL — 2026-12-02

- **Configuração** — NX809J/API 36 com Snapdragon Webcam Lab debug 0.9.0 (`versionCode=18`), PC e telefone na LAN. `tools/phone_synthetic_roundtrip.ps1` enviou vídeo sintético SRT ao telefone, que devolveu H.264/MPEG-TS/SRT a um receptor FFmpeg no PC por 18 s. A tela estava desbloqueada e o app em primeiro plano. Sem webcam, áudio, captura de tela ou alteração de Firewall.
- **Entrada e saída** — A entrada SRT conectou; a telemetria registrou primeiro pacote MPEG-TS de 1316 bytes e `input_video_size=1280x720`. O receptor PC reconheceu H.264 1280×720 e recebeu **541 quadros em 18,00 s** (cerca de **30,1 FPS**). O app registrou `output_open=true` e `output_streaming=true`.
- **FPS e tempos EGL** — Após a janela parcial de inicialização (18,6 FPS), as 19 janelas completas ficaram entre 29,7 e 30,2 FPS, com 30–31 amostras por janela. Percentis observados em cada janela, em milissegundos:

  | Etapa medida | p50 observado | p95 observado | p99 observado |
  | --- | ---: | ---: | ---: |
  | `updateTexImage` + matriz/timestamp | 0,155–0,254 | 0,482–1,224 | 0,512–4,037 |
  | EGL submit ao encoder | 0,411–0,617 | 0,870–2,895 | 0,933–2,895 |
  | EGL submit à prévia | 0,510–0,732 | 0,787–1,942 | 0,916–2,242 |

- **Interpretação e limites** — Os tempos EGL são duração de parede das chamadas medidas; não isolam tempo de GPU e não são latência de rede ou ponta a ponta. O receptor encerrou intencionalmente aos 18 s; o app então programou retry de saída para `socket_closed`. Como o fechamento foi o limite planejado do ensaio, isso não demonstra reconexão após falha independente nem estabilidade prolongada. Este reteste usou receptor FFmpeg; a gravação OBS sustentada registrada acima foi feita com o app 0.8.5, e precisa ser repetida com 0.9.0.
- **Limpeza e progresso** — O script encerrou a Activity debug e seus processos FFmpeg. Não foi criada gravação de vídeo. Nenhum item foi marcado: total **8/87**, M1 **2/7**; `AND-02`, `AND-09` e `SPIKE-04` continuam abertos. Próximo passo: executar o 0.9.1 em sessão sintética, repetir no OBS e provocar uma interrupção controlada durante a transmissão para avaliar recuperação e a nova coleta de recursos.

## Android 0.9.1 — diagnóstico local de recursos — 2026-12-02

- **Implementação** — Adicionado sampler local a cada 2 s, ativo somente enquanto uma sessão de entrada estiver solicitada. Expõe CPU do processo como porcentagem da capacidade total dos núcleos disponíveis, PSS do app, RAM disponível/total, indicação de pouca RAM e estado térmico do sistema. A amostra é registrada somente no arquivo local de diagnóstico debug; não há novas permissões ou envio de dados. GPU/NPU e bitrate real continuam indisponíveis. PSS pode omitir alocações gráficas protegidas.
- **Build** — `:app:assembleDebug` passou para `versionName=0.9.1`, `versionCode=19`; persistem somente os avisos anteriores de depreciação de `statusBarColor` e `navigationBarColor`. APK debug: 24.707.599 bytes; SHA-256 `D3B70E654900DE1AC2C8E2F597C66B3CB888EAF146BAB57E0389E40A1C96CEAC`.
- **Instalação e limite** — `adb install -r` retornou `Success`; `dumpsys package` confirmou `versionName=0.9.1`, `versionCode=19` no NX809J/API 36. O telefone está bloqueado após a instalação, então a telemetria ainda não foi executada nem observada. O build e a instalação não comprovam valores, custo de coleta ou estabilidade no hardware.
- **Progresso** — Nenhuma tarefa foi marcada; o total permanece **8/87**, M1 **2/7**, e `AND-10` continua aberto. A captura de webcam não foi usada.

## Android 0.9.2 — contadores por etapa do vídeo — 2026-12-02

- **Implementação** — A tela de diagnóstico agora mostra os contadores de quadros observados na ponte EGL e submetidos à prévia e à superfície do encoder. Como cada contador reinicia em um ciclo de vida diferente, a interface os identifica como indicadores por etapa e não como perdas de rede. O ensaio `phone_synthetic_roundtrip.ps1` apaga o log anterior e exige um evento de submissão ao encoder, H.264 recebido no PC, pelo menos duas amostras atuais de recursos e percentis EGL.
- **Build/instalação** — `:app:assembleDebug` passou para `versionName=0.9.2`, `versionCode=20`, com apenas os avisos existentes de depreciação de `statusBarColor` e `navigationBarColor`. `adb install -r` retornou `Success`; `dumpsys package` confirmou 0.9.2 no NX809J/API 36. APK SHA-256 `4C7F71755FFE557DE450B052004EB98E3D7C1D593F04451F6ECC4A7D75D3C067`.
- **Verificações estáticas** — O parser PowerShell aceitou o script atualizado e um fixture de linha `runtime_resources` válido passou pela extração dos campos numéricos. Não foi executado um round-trip nesta versão.
- **Limite e progresso** — O ADB ainda mostra `NotificationShade` e `mDreamingLockscreen=true`; não iniciei a sessão nem tentei desbloquear o aparelho. Contadores, métricas 0.9.1 e saída H.264 da 0.9.2 não foram observados em runtime. Nenhum item foi marcado; permanecem **8/87** tarefas, M1 **2/7** e `AND-10` aberto. A webcam física não foi usada.

## Round-trip sintético Android 0.9.2 — aviso de DTS repetido — 2026-12-02

- **Configuração** — NX809J/API 36, Snapdragon Webcam Lab 0.9.2 (`versionCode=20`), PC `192.168.0.237` e telefone `192.168.0.193`. Fonte sintética PC → Android e receptor FFmpeg no PC; duração-alvo de 18 s. Sem webcam, áudio ou captura de tela, e sem alteração de Firewall.
- **Fluxo recebido** — O receptor decodificou 541 quadros H.264 em 1280×720 por 18,01 s, média aproximada de 30,0 FPS (29,97 informados pelo fluxo). A versão 0.9.2 registrou 11 amostras de recursos; 10 tinham CPU numérica (4,3–6,6% da capacidade reportada de 8 núcleos), PSS entre 86,3 e 157,5 MiB, RAM disponível entre 5396 e 5662 MiB e estado térmico `normal`. As janelas de FPS após a parcial inicial ficaram em 29,9–30,2. Tempos EGL são durações de parede das chamadas, não latência ponta a ponta nem tempo puro de GPU; faixas p50/p95/p99 estão preservadas nos logs locais do ensaio.
- **Defeito observado** — O FFmpeg registrou `non monotonically increasing dts` com `311 >= 311` por volta de 10,24 s. O processo continuou e terminou a decodificação dos 541 quadros, mas o aviso mostra que o fluxo não tem uma linha temporal limpa. O script daquela execução ainda não falhava diante desse aviso.
- **Correção candidata** — A 0.9.3 (v21) detecta timestamp repetido/retrocedido em `SurfaceTexture`, pula a submissão desse quadro ao encoder, mantém a atualização da prévia e registra o contador. A build, a instalação e a análise estática passaram. Ela não está validada dinamicamente: é preciso confirmar se a origem realmente aparece como PTS não monotônico e se o receptor deixa de emitir aviso DTS, com zero quadros descartados pelo guard.
- **Limites e progresso** — Esse ensaio valida o caminho sintético PC → NX809J → FFmpeg no PC apenas para a versão 0.9.2; não valida a 0.9.3, a EMEET S600L, OBS, prévia visual, recuperação independente, áudio ou latência ponta a ponta. Nenhuma caixa foi marcada: total **8/87**, M1 **2/7**. O teste 0.9.3 aguardará confirmação ADB de tela desbloqueada; não haverá tentativa de contornar a tela de bloqueio.

## Android 0.9.3 — round-trip sintético repetido com timestamps — 2026-12-02

- **Configuração** — NX809J/API 36, Snapdragon Webcam Lab debug 0.9.3 (`versionCode=21`), PC Windows e fonte sintética local `pc_agent.ps1`. Duas sessões independentes de cerca de 18 s PC → telefone → receptor FFmpeg no PC, executadas com `-TraceTimestamps`. O telefone estava desbloqueado. Sem webcam externa, áudio, captura de tela ou mudança no Firewall.
- **Transporte e timestamps** — As duas execuções conectaram como caller e receberam vídeo H.264 1280×720. O PC recebeu 541 quadros na primeira e 540 na segunda. FFmpeg registrou 542 amostras PTS monotônicas em cada sessão, não reportou DTS não monotônico e terminou com estatísticas finais limpas. O contador Android `non_monotonic_decoder_pts` ficou em zero nas duas execuções; portanto a proteção de descarte não foi acionada. A diferença de um quadro entre sessões foi observada, mas sem contadores correlacionados não deve ser interpretada como perda de rede.
- **Taxa e recursos** — Na primeira sessão, depois da janela inicial parcial, o FPS decodificado variou de 29,7 a 30,5. Foram registradas 11 amostras de recursos; 10 continham CPU numérica (4,3–6,1% da capacidade reportada de 8 núcleos), PSS de 86,4–153,2 MiB, RAM disponível de 5857–6090 MiB e estado térmico `normal`. Houve 20 janelas de tempos EGL. Faixas p50/p95/p99 entre janelas: atualização de textura 0,156–0,231 / 0,497–1,041 / 0,497–1,454 ms; submissão ao encoder 0,170–0,630 / 0,721–1,294 / 0,721–2,261 ms; submissão à prévia 0,144–0,646 / 0,909–6,640 / 1,086–6,640 ms. São durações de parede das chamadas, não latência ponta a ponta nem tempo puro de GPU; a prévia teve um pico de 6,64 ms.
- **Interpretação** — O fluxo 0.9.3 completou duas sessões sem aviso temporal do FFmpeg. O DTS duplicado visto uma vez no 0.9.2 não se reproduziu; como não houve PTS repetido/retrocedido no 0.9.3, não se comprovou que a nova guarda seja a causa do resultado. Repetir no OBS e provocar falha independente antes de declarar M1 concluído.
- **Limites e progresso** — Eventos de submissão às superfícies de prévia e encoder e telemetria foram observados, mas a imagem da prévia não foi examinada. Não há evidência de webcam EMEET, áudio, latência ponta a ponta, gravação OBS nessa versão ou recuperação após interrupção independente. Nenhuma caixa foi marcada: **8/87** no total, M1 **2/7**. O código de saída do processo FFmpeg não foi exposto pelo Windows; o script confirmou que o processo encerrou e que o log continha estatística final limpa, sem erro fatal.
- **Resumo sanitizado** — [evidência das duas sessões](evidence/android_0.9.3_roundtrip_summary.md). Logs brutos ficaram em `%TEMP%\snapdragon-roundtrip-*` e não foram adicionados ao repositório.

## Android 0.9.3 — integração sintética com OBS sem gravação — 2026-12-02

- **Configuração** — NX809J/API 36, app debug 0.9.3 (`versionCode=21`), Windows e OBS Studio 33.0.3 com obs-websocket 5.7.6. O agente do PC publicou padrão MPEG-TS/H.264 pela entrada SRT; o telefone recebeu, encaminhou à prévia e encoder, e retornou por SRT a uma Media Source temporária no OBS. Duração configurada: 18 s; portas padrão 39712/39713. Nenhuma webcam, áudio, captura de tela do telefone, gravação de arquivo ou regra de Firewall foi usada.
- **Resultado OBS** — A fonte informou `OBS_MEDIA_STATE_PLAYING`; o FPS ativo do OBS foi ~30. Seis amostras PNG obtidas da fonte sintética em memória tinham resolução 1280×720 e seis hashes diferentes.
- **Resultado Android** — O diagnóstico privado registrou entrada 1280×720, submissões à prévia e ao encoder até a contagem 540, e `output_open=true`/`output_streaming=true`. O ensaio integrado terminou com sucesso.
- **Harness** — `tools/obs_synthetic_roundtrip.ps1` autentica no WebSocket temporário, cria e remove a cena/fonte de teste, trata avisos de stderr do ADB sem os confundir com falha, encerra a instância OBS iniciada e restaura a configuração original. Verificação após execução: processo OBS encerrado; `server_enabled=false`, autenticação ainda ativada e porta original 4455.
- **Limites e progresso** — As imagens foram comparadas por dimensão/hash e não examinadas visualmente. Não houve correlação de timestamps ou medição de latência ponta a ponta, interrupção independente/reconexão, áudio, gravação OBS ou webcam física. O teste confirma a rota de vídeo sintético 0.9.3 até uma fonte OBS ativa, mas não satisfaz os critérios de timestamps e recuperação de `SPIKE-04`. Nenhuma caixa mudou: M1 **2/7**, total **8/87**. Evidência: [resumo integrado](evidence/android_0.9.3_obs_integration_2026-12-02.md).

## S600L física — enumeração e captura no PC — 2026-12-06

- **Dispositivo** — EMEET SmartCam S600L presente no Windows por USB, VID `328F`, PID `00EF`. `pc_agent.ps1 -Mode devices` produziu `cam-51918c6ee6c5` e repetiu o mesmo identificador em duas enumerações; a ferramenta não exibiu o moniker bruto nem número de série. `-Mode formats -DeviceId cam-51918c6ee6c5` enumerou modos sem iniciar a câmera; o código de saída da consulta agora é sucesso quando o FFmpeg lista os modos e encerra a enumeração DirectShow.
- **Modos anunciados** — MJPEG: 3840×2160@30, 2560×1440@30, 1920×1080@30–60, 1280×960@30, 1280×720@30–60, 1024×576@30–60, 960×720@30, 800×600@30, 640×480@30 e 640×360@30–60. YUY2: 640×480@30 e 640×360@30. Não foi determinado o limite de largura de banda USB nem inspecionados HID/UAC.
- **Captura negociada** — FFmpeg 9.1 Full (Gyan) abriu a câmera via DirectShow e descartou os quadros no muxer `null`. 1280×720@30: 240 quadros/7,99 s; 1920×1080@30: 240/7,99 s; 1920×1080@60: 481/8,01 s. Em sondagens curtas, o FFmpeg identificou explicitamente MJPEG, resolução e FPS negociados para 1080p30/60. Os modos sustentaram aproximadamente a taxa pedida nestas capturas curtas.
- **4K** — 3840×2160@30 foi anunciado, mas a captura local processou 135 quadros em 7,96 s (~16 FPS), com avisos de buffer DirectShow cheio e quadros descartados. O log indicou velocidade de processamento abaixo de tempo real. Isso descreve o PC/FFmpeg e decodificação usados neste teste; não demonstra que a câmera seja incapaz de 4K30 com outra configuração/backend.
- **Privacidade e escopo** — Nenhuma imagem ou gravação foi salva; FFmpeg enviou os quadros de teste ao muxer `null`. Não houve conexão com o NX809J/OBS, captura de áudio, medição de latência, estabilidade prolongada, controle UVC/HID ou alteração do Firewall. O telefone estava bloqueado durante a preparação do round-trip; ele não foi iniciado.
- **Progresso** — Evidência suficiente para marcar `WIN-02` e `WIN-03`; total **10/87**, M2 **4/9**. `WIN-04/05`, `HW-01/02` e integração PC → NX809J → OBS continuam abertos. Evidência detalhada: [sondagem física S600L](evidence/s600l_pc_capture_probe_2026-12-06.md).

## S600L física — round-trip e retomada no OBS — 2026-12-06

- **Configuração** — EMEET SmartCam S600L conectada por USB ao PC; NX809J/API 36 com Snapdragon Webcam Lab debug 0.9.3 (`versionCode=21`, APK SHA-256 `3A78E7A61E8B4FF6AFBA416CF257778BF0A206C35D8F29C475990F286643E321`); agente PowerShell/FFmpeg 9.1 Full (Gyan); OBS Studio 33.0.3/obs-websocket 5.7.6. A captura DirectShow foi explicitamente somente vídeo; não foi aberta a câmera do telefone.
- **Round-trip de 18 s** — A S600L negociou MJPEG 1280×720@30; o PC enviou H.264 1280×720@30 pelo SRT. Android registrou `input_video_size=1280x720`, submissões à prévia/encoder até 540 e `output_open=true`/`output_streaming=true`. A Media Source do OBS ficou `PLAYING`, ~30 FPS, com seis amostras 1280×720 e seis hashes distintos.
- **Recuperação de 36 s** — O listener físico recebeu pausa configurada de 5 s depois de 12,9 s; o reinício ocorreu em 20,3 s (7,4 s após a parada inicial, incluindo encerramento/partida do processo). Android registrou `player_is_playing=false`, `read_failed` (`SocketException`) e depois `player_is_playing=true`. O OBS recebeu oito amostras distintas, incluindo cinco amostras distintas após a reinicialização. Os contadores do encoder avançaram de 360 para mais de 1.000 durante a sessão. O primeiro ensaio realçou uma expectativa errada do harness: ele procurava `input_reconnect_scheduled`, mas a retomada observada veio após o evento de socket/read e não emitiu esse marcador. O critério foi corrigido para exigir falha de transporte, retomada do player e novos quadros OBS; a repetição passou.
- **Áudio e limpeza** — O harness desativou temporariamente os dispositivos de áudio globais e fontes WASAPI da coleção OBS e restaurou os arquivos byte a byte. O log final não registrou inicialização WASAPI nem referência ao microfone S600L. Nenhum vídeo/áudio foi gravado; as amostras OBS ficaram em memória para dimensões e hashes. OBS encerrou, WebSocket voltou desativado na porta 4455, nenhuma regra de Firewall foi alterada.
- **Limites e progresso** — O teste prova vídeo físico 720p30 e uma recuperação após interrupção do listener, não recuperação após perda real de Wi-Fi, latência ponta a ponta, timestamps correlacionados, sincronismo A/V, inspeção visual da prévia ou estabilidade de 30/60 min. Nenhuma caixa foi marcada: **10/87**, M1 **2/7**, M2 **4/9**; `SPIKE-04`, `WIN-04`, `OBS-03/04` e `HW-01/03/04` seguem abertos. Evidência resumida: [round-trip físico](evidence/s600l_phone_obs_roundtrip_2026-12-06.md); logs brutos permaneceram fora do Git em `%TEMP%` e no log local do OBS.

## Perfil de baixa latência e orientação — 2026-12-06

- **Build** — Snapdragon Webcam Lab 0.9.4 (`versionCode=22`), APK SHA-256 `AE060001A6EF6A69432174DE92057206C858F96E42912C9829FD3CB4FCF19736`; `assembleDebug` e instalação ADB passaram. O agente PowerShell passou na análise sintática.
- **Configuração de transporte** — 60 ms SRT nas duas pernas (`latency=60000` nas URLs do PC/OBS e Android); Media Source OBS com `buffering_mb=0`; vídeo somente, sem áudio, gravação ou mudança no Firewall. A biblioteca srtdroid converte o valor da URL de microssegundos para milissegundos antes de configurar a opção nativa.
- **Atraso sintético estimado** — No padrão de 18 s, a entrada Android registrou `open_begin` em `2026-12-06T11:11:08.320Z`. Uma amostra OBS obtida em `2026-12-06T11:11:23.709Z` continha PTS `00:00:15.233`; a diferença nominal calculada foi **156 ms** (`hora da amostra − abertura SRT − PTS`). Os relógios do Android e PC não foram sincronizados por uma fonte comum; o valor não é uma medida precisa. Há também incerteza de pelo menos um quadro a 30 FPS e do instante de amostragem; não inclui exposição/captura da webcam física.
- **Fila Android** — O primeiro ajuste com `DefaultLoadControl` ainda deixava cerca de 776–822 ms no contador do player. A implementação padrão do Media3 aplica piso de 500 ms ao carregamento; foi substituída uma regra para SRT em tempo real com teto de 250 ms e início em 50 ms. No ensaio físico final, a amostra do LoadControl teve p50 ~245 ms; `player.totalBufferedDuration` teve p50 557 ms e p95 632 ms. Esses contadores medem buffers diferentes e não equivalem à idade do frame no OBS. Referência: [código oficial DefaultLoadControl](https://github.com/androidx/media/blob/release/libraries/exoplayer/src/main/java/androidx/media3/exoplayer/DefaultLoadControl.java).
- **Orientação** — O EGL deixou de inverter manualmente as coordenadas de textura além de aplicar a matriz atualizada por `SurfaceTexture`. O retorno sintético mostrou o contador no topo, legível e na orientação correta. A transformação de amostras usa a matriz retornada por `SurfaceTexture.getTransformMatrix`; [documentação Android](https://developer.android.com/reference/android/graphics/SurfaceTexture).
- **Ensaio físico final** — S600L por USB somente ao PC, MJPEG negociado a 1280×720@30; 60 s completos, agente FFmpeg sustentado a 30 FPS, OBS a 30 FPS e 8/8 amostras com hashes distintos. Android confirmou entrada 1280×720, submissões à prévia e encoder e saída SRT aberta/em streaming. Nenhuma imagem da câmera foi salva ou inspecionada; portanto o funcionamento do fluxo físico está confirmado, mas a orientação visual específica do feed da S600L ainda precisa de confirmação no OBS.
- **Rede e estabilidade** — Ping ICMP PC→telefone (`192.168.0.193`): 5/5 respostas, 23–99 ms, média 72 ms. Isso não é RTT SRT, mas indica variação na LAN; o perfil de 60 ms passou neste ensaio de 60 s, sem comprovar perda zero de SRT nem justificar reduzir ainda mais a janela. OBS fechou e o WebSocket retornou desativado na porta 4455; as configurações temporárias de áudio/cenas foram restauradas.
- **Progresso** — Nenhuma tarefa foi marcada: total **10/87**, M1 **2/7**. `SPIKE-04` permanece aberto para medir latência física com timestamps/captura correlacionados, repetir estabilidade, validar áudio e confirmar visualmente a imagem física.

Detalhes sanitizados: [evidência de baixa latência e orientação](evidence/s600l_low_latency_orientation_2026-12-06.md). Os logs brutos permaneceram em `%TEMP%`; somente o frame de orientação sintético foi inspecionado e não foi adicionado ao repositório.

## Orientação física da S600L confirmada no OBS — 2026-12-06

- **Diagnóstico visual** — A prévia OBS do fluxo físico com `hflip,vflip` mostrou pessoa e ambiente de cabeça para baixo. O filtro de 180° era a causa da inversão neste posicionamento da S600L.
- **Correção** — `tools/pc_agent.ps1 -Mode camera` e `tools/measure_physical_camera_roundtrip.ps1` agora usam `-CameraRotationDegrees 0` por padrão. A opção `180` segue disponível; `obs_synthetic_roundtrip.ps1` agora encaminha esse parâmetro ao agente.
- **Ensaio físico integrado** — EMEET S600L ligada por USB somente ao PC; DirectShow MJPEG 1280×720@30; Snapdragon Webcam Lab 0.9.6 no NX809J/API 36; SRT a 30 ms por perna. O ensaio de 36 s recebeu fluxo no OBS em estado `PLAYING`, com 8/8 amostras distintas, dimensão 1280×720 e ~30 FPS. Android registrou entrada, submissões à prévia e encoder e saída SRT aberta/em streaming. A prévia foi inspecionada durante a execução e mostrou a orientação correta.
- **Privacidade e limites** — O harness manteve as amostras apenas em memória para dimensões/hash. Nenhum arquivo de imagem, vídeo ou áudio foi salvo. Configurações temporárias de OBS e entradas globais de áudio foram restauradas. Latência física, áudio e estabilidade longa continuam pendentes.
- **Progresso** — Nenhuma caixa foi marcada: total **10/87**, M1 **2/7**, M2 **4/9**. Evidência: [ensaio físico com correção visual](evidence/s600l_android_0.9.6_orientation_fix_2026-12-06.md). Logs brutos ficaram em `%TEMP%` e não foram adicionados ao Git.

## S600L girada: retorno físico pelo NX809J a FFmpeg — 2026-12-06

- **Configuração** — S600L USB somente no PC; agente DirectShow/FFmpeg 9.1 com rotação de 180°; NX809J/API 36 com Snapdragon Webcam Lab 0.9.4 (`versionCode=22`); SRT 60 ms nas duas pernas. O retorno foi recebido por FFmpeg local no PC, sem OBS.
- **Resultado** — Android registrou entrada 1280×720, submissões à prévia e ao encoder, e `output_open=true`/`output_streaming=true`. O receptor FFmpeg decodificou 450 quadros H.264 1280×720 durante 15 s e descartou tudo no muxer `null`. Não houve `player_error`. Um `read_failed`/`SocketException` apareceu depois que o limite planejado encerrou o agente de origem; não ocorreu durante os 15 s de retorno medidos.
- **Privacidade/limites** — Nenhuma imagem, áudio ou gravação foi salva. O teste não usou OBS, portanto confirma transporte/processamento físico até um receptor FFmpeg, não a inspeção visual da rotação nem a integração atual automatizada do OBS. A execução anterior do OBS encontrou diálogo de recuperação e não iniciou uma captura.
- **Progresso** — Nenhuma caixa foi marcada: total **10/87**, M1 **2/7**, M2 **4/9**. Evidência: [retorno físico da S600L pelo telefone](evidence/s600l_phone_return_ffmpeg_probe_2026-12-06.md). Logs brutos ficaram em `%TEMP%`.

## Comparação de atraso sintético e perfil padrão — 2026-12-06

> **Atualização:** a comparação abaixo foi supersedida em 2026-12-06. Foi encontrado buffering no receptor FFmpeg e os números dela não representam a medição corrigida; veja a seção de recalibração no final deste arquivo.

- **Método** — Padrão sintético PC → NX809J → PC, ID binário de quadro e relógio monotônico comum no PC. Um leitor contínuo amostrou a saída em memória antes da origem começar. A idade cobre as duas pernas SRT e o processamento Android, não a exposição da webcam, OBS ou display. Sem webcam, áudio, captura de tela ou arquivo de mídia.
- **Perfis, versão 0.9.6** — Cada execução durou 24 s e foi comparada na janela 4–20 s: SRT 20 ms por perna p50 863,5/p95 894,3 ms; 30 ms 805,3/851,8 ms; 40 ms 876,9/889,9 ms; 60 ms 915,2/931,7 ms. O perfil padrão de 30 ms foi o mais rápido; os quatro não mostraram erro fatal ou esgotamento de reconexões.
- **Fila e início** — No perfil de 30 ms, `totalBufferedDuration` p50 133/p95 414 ms; LoadControl p50 112/p95 118 ms. Catch-up passou por 1,10× e 1,00×. O intervalo 0–4 s teve p50 1.435 ms/p95 4.644 ms com rajada de quadros antigos; o início ainda precisa de trabalho. O decoder `c2.qti.avc.decoder` é hardware, mas não anuncia `FEATURE_LowLatency`, portanto `KEY_LOW_LATENCY` não foi forçado.
- **Build** — Android 0.9.6 (`versionCode=24`, SHA-256 `8AFFA39BCB803193B68CF948E1FBF8328C5483165D54EA17CF5F99BDA3A15B0D`), compilado, instalado e medido.
- **Progresso** — Nenhuma tarefa foi marcada; total **10/87**. Evidência: [comparação sintética](evidence/synthetic_latency_profile_comparison_2026-12-06.md). Logs brutos ficaram em `%TEMP%`.

## Recalibração do medidor sintético de latência — 2026-12-06

- **Correção do harness** — O receptor FFmpeg local passou a usar `-fflags +nobuffer -flags low_delay`; o script também monta argumentos compatíveis com Windows PowerShell 5.1. A fonte e o pipeline Android não foram alterados nesta calibração.
- **Resultado único a 30 ms por perna** — 531 IDs de quadro consecutivos pareados entre origem e retorno, com aproximadamente 30 FPS. Idade completa p50 311,6 ms/p95 468,0 ms; janela estável de 4–20 s: 404 amostras, p50 307,5 ms/p95 330,1 ms. P50 por janelas 4–8/8–12/12–16/16–20 s: 284,0/295,8/313,4/313,1 ms.
- **Diagnósticos Android** — Buffer do player p50 121/p95 528 ms; buffer LoadControl p50 113/p95 116 ms. O decoder QTI não anuncia suporte a `FEATURE_LowLatency`. A variante medida solicitou `MediaFormat.KEY_LATENCY=0` no encoder, sem confirmação do codec. O A/B com a build sem essa dica ainda aguarda o telefone desbloqueado; não atribuir o resultado à opção nem alterar o perfil padrão com uma só execução.
- **Limites** — Medição PC→PC inclui as duas pernas SRT e processamento Android; não mede exposição da webcam, OBS ou display. Sem webcam, microfone, captura de tela ou gravação de mídia. Logs locais ficaram em `%TEMP%`.
- **Progresso** — Nenhuma tarefa foi marcada; total permanece **10/87**. Evidência: [recalibração e limites](evidence/synthetic_latency_profile_comparison_2026-12-06.md).

## Build 0.9.7: dica de porta de retorno — 2026-12-06

- **Alteração** — O campo de retorno do Android agora sugere UDP 9999 e informa que o OBS deve escutar nessa porta; a entrada PC → telefone usa UDP 9998. O guia no README apresenta as duas pontas com URLs SRT. Isso corrige a sugestão confusa que apontava o retorno para a porta de entrada.
- **Build e instalação** — `:app:assembleDebug` passou; `adb install -r` retornou `Success`; o NX809J/API 36 confirmou `versionName=0.9.7`, `versionCode=25`. APK SHA-256: `AB781980B80C385A7D0FF72467633A51333C4CF0499563907AE9D6C925EF759E`. Kotlin manteve apenas os avisos conhecidos de APIs de cor de barras depreciadas.
- **Limite** — A tela do 0.9.7 ainda não foi inspecionada visualmente. Uma validação física posterior do fluxo PC → telefone → OBS passou, registrada a seguir. Nenhuma regra de Firewall foi criada ou alterada.
- **Licenças/topologia** — `docs/ARCHITECTURE.md` agora lista portas candidatas, política de Firewall e licenças/versões diretas; `THIRD_PARTY_NOTICES.md` identifica SRT 1.5.7/MPL-2.0 e OpenSSL 3.5.1/Apache-2.0 incluídos via srtdroid. O SBOM transitivo ainda falta.
- **Progresso** — Nenhuma tarefa foi marcada; total permanece **10/87**. `ARCH-04` continua aberto até comparação de transporte, metas de latência/áudio e SBOM.

## Round-trip físico da S600L no Android 0.9.7 e OBS — 2026-12-06

- **Harness** — `tools/obs_synthetic_roundtrip.ps1` agora confere a versão instalada contra `versionName` e `versionCode` do Gradle, em vez de rejeitar builds novos com a mensagem fixa de 0.9.6.
- **Configuração** — EMEET S600L USB somente no PC, DirectShow MJPEG 1280×720@30, rotação PC 0°, NX809J/API 36 com 0.9.7 (`versionCode=25`, SHA-256 `AB781980B80C385A7D0FF72467633A51333C4CF0499563907AE9D6C925EF759E`), SRT 30 ms por perna; OBS 33.0.3/obs-websocket 5.7.6, sessão 18 s.
- **Resultado** — OBS recebeu a Media Source em `PLAYING`, ~30 FPS; seis amostras em memória foram 1280×720 com hashes distintos. Android registrou entrada, prévia, encoder e saída SRT aberta/em streaming. Nenhum erro fatal foi observado.
- **Limites/limpeza** — Esta sessão original não inspecionou a orientação. Um reteste visual físico posterior no 0.9.7, com 0°, confirmou a imagem em pé no retorno do OBS; a inversão relatada não foi reproduzida. Latência física e áudio ainda não foram medidos. O reteste consultou uma única amostra visual local, sem gravar vídeo/áudio nem adicionar imagem ao Git; OBS e configurações temporárias foram restaurados.
- **Progresso** — Nenhuma tarefa foi marcada; total **10/87**. Evidência: [round-trip físico 0.9.7](evidence/s600l_android_0.9.7_physical_roundtrip_2026-12-06.md).

## Repetição do perfil de latência sintética — 2026-12-06

- **30 ms, build 0.9.7 sem dica experimental** — Duas execuções deram 817 amostras estáveis agregadas (4–20 s), p50 **300,7 ms** e p95 **330,1 ms**. P50/p95 individuais: 298,8/366,8 ms e 302,7/316,2 ms.
- **Comparação da dica do encoder** — A execução experimental `KEY_LATENCY=0` mediu 307,5/330,1 ms; não mostrou ganho de p50 e o p95 igualou o agregado 30 ms. A dica permanece fora do código.
- **20 ms** — Uma execução a 20 ms deu p50/p95 estável **375,9/394,8 ms**, 506 IDs retornados versus 532 nos ensaios de 30 ms; buffer do player p50 205 ms. Perfil pior neste aparelho/rede.
- **Progresso** — Nenhuma tarefa foi marcada. Latência p95 continua acima da meta MVP de 250 ms e o total permanece **10/87**. Evidência: [comparação sintética recalibrada](evidence/synthetic_latency_profile_comparison_2026-12-06.md).

## Perfil 25 ms repetido e experimento de buffer — 2026-12-06

- **25 ms no 0.9.7** — Duas execuções sintéticas de 24 s deram 407 amostras estáveis cada (4–20 s). Individualmente: p50/p95 **292,1/301,1 ms** e **304,1/333,3 ms**; agregado de 814 amostras **296,1/329,6 ms**. O ganho contra 30 ms (300,7/330,1 ms em 817 amostras) não se repetiu de forma consistente; manter 30 ms como padrão provisório.
- **Buffer 0.9.8 descartado** — Variante com teto Android de 60 ms e início/retomada 20/40 ms compilou e instalou, mas ficou instável: p50/p95 estável **485,4/693,4 ms**, 328 amostras; apenas 326 IDs únicos pareados, `ERROR_CODE_FAILED_RUNTIME_CHECK` e reconexão. O player foi restaurado para 0.9.7 com o teto 120/50/100 ms. APK 0.9.8 experimental: SHA-256 `63146830650E17102CFC73BAF9E5F26DCB87FD594FF74744E567A9688B7EA38D`.
- **Build restaurado** — `:app:assembleDebug` passou e `adb install -r -d` reinstalou 0.9.7 no NX809J/API 36. Versão confirmada: `versionName=0.9.7`, `versionCode=25`; SHA-256 `AB781980B80C385A7D0FF72467633A51333C4CF0499563907AE9D6C925EF759E`.
- **Progresso** — Nenhuma caixa foi marcada; total **10/87**. A latência medida ainda excede a meta MVP p95 ≤250 ms. Evidência e limites: [comparação sintética](evidence/synthetic_latency_profile_comparison_2026-12-06.md).

## Ajuste de buffer e diagnóstico do live edge — 2026-12-06

- **Teto de 100 ms** — APK experimental 0.9.8 (`versionCode=26`, SHA-256 `C9D85929D5BA71FB851A648D9D67DE0D9C1BDB2FFCAC0967D313B21ADE415874`) manteve buffers de início/retomada 50/100 ms e reduziu apenas o teto de 120 para 100 ms. A execução retornou 531 IDs únicos sem erro de player. p50/p95 completos: **314,1/358,8 ms**; recorte estável (407 amostras): **314,4/329,7 ms**. `totalBufferedDuration` p50/p95 136/339 ms; LoadControl 95/97 ms. Não houve ganho contra o 0.9.7 (300,7/330,1 ms estáveis), e o p50 piorou.
- **Diagnóstico Media3** — A sessão informa `isCurrentMediaItemLive=true`, `isCurrentMediaItemDynamic=false` e `currentLiveOffset=TIME_UNSET`. O `ProgressiveMediaSource` publica `isDynamic=false`; streams progressivos não expõem uma live window para o controle automático de live edge do Media3. Isso limita a correção de atraso existente, que reage ao buffer sem medir o live edge. A causa explica uma limitação do desenho, mas não foi isolada como fonte única dos ~300 ms. Referências primárias: [guia Media3](https://developer.android.com/media/media3/exoplayer/live-streaming), [fonte de ProgressiveMediaSource](https://github.com/androidx/media/blob/release/libraries/exoplayer/src/main/java/androidx/media3/exoplayer/source/ProgressiveMediaSource.java).
- **Decisão** — Descartar os dois ajustes 0.9.8 de buffer: teto 60 ms causou instabilidade/erro; teto 100 ms não melhorou a latência. NX809J e fonte restaurados a 0.9.7 com teto 120 ms. Próxima investigação: `SPIKE-02`, comparar WebRTC ou uma ingestão com live edge/eliminação controlada de quadros antigos, sem alterar o SRT de referência de 30 ms.
- **Progresso** — Nenhuma caixa foi marcada; total **10/87**; meta p95 ≤250 ms segue aberta. Evidência: [experimentos e diagnóstico](evidence/synthetic_latency_profile_comparison_2026-12-06.md).

## Round-trip físico da S600L no Android 0.9.6 e OBS — 2026-12-06

- **Configuração** — EMEET S600L por USB somente no PC, MJPEG 1280×720@30, rotação 180° aplicada no agente Windows, NX809J/API 36 com APK 0.9.6 e SRT a 30 ms por perna. O telefone recebeu e processou o vídeo e devolveu H.264 ao PC.
- **Receptor FFmpeg** — A sessão de 30 s retornou 891 quadros em 29,20 s de PTS (~30,48 FPS). Android reportou entrada 1280×720, prévia e encoder em avanço, saída SRT aberta/em streaming; não houve retry de conexão nem erro fatal de player/saída/FFmpeg.
- **OBS** — Em sessão física separada de 18 s, OBS 33.0.3/obs-websocket 5.7.6 reportou `PLAYING`, ~30 FPS, seis amostras 1280×720 com hashes distintos. Entrada/prévia/encoder Android e saída aberta/em streaming também foram observados. A cena temporária e a desativação de entradas globais de áudio foram restauradas.
- **Limites** — FFmpeg descartou os quadros no muxer `null`; OBS consultou amostras em memória. Nenhum vídeo, imagem ou áudio foi salvo. A rotação foi aplicada, mas ninguém confirmou visualmente se a cena física ficou em pé. A latência física, áudio, perda real da rede e estabilidade longa continuam sem medição.
- **Progresso** — Nenhuma caixa foi marcada; total **10/87**. Evidência: [S600L no Android 0.9.6 e OBS](evidence/s600l_android_0.9.6_physical_roundtrip_2026-12-06.md). Logs brutos permaneceram em `%TEMP%`.

## Terceira variante de catch-up — 2026-12-06

- **Configuração** — APK 0.9.8 experimental (`versionCode=26`, SHA-256 `20013704F97805C3FCA23B7570FC45A2A2FF3EF384890D1C1E732928F3F4554C`), teto LoadControl mantido em 120 ms; catch-up 1,05× a partir de 150 ms, 1,10× acima de 300 ms e 1,0× até 100 ms. Fonte sintética 1280×720@30; SRT 30 ms por perna; duração 24 s.
- **Resultado** — 531 IDs únicos retornados. Recorte estável 4–20 s: 400 amostras, p50/p95 **311,9/338,8 ms**; ensaio completo: **317,4/446,5 ms**. A janela inicial teve p95 509,6 ms. O buffer chegou a 709 ms, o player acelerou uma vez para 1,10× e retornou a 1,0× quando caiu a 91 ms. Sem erro do player; `read_failed` ocorreu após o limite normal do ensaio encerrar o emissor.
- **Decisão** — Contra 0.9.7 a 30 ms (p50/p95 estáveis 300,7/330,1 ms), a variante piorou p50 em 11,2 ms e p95 em 8,7 ms. Descartada; código e NX809J restaurados a 0.9.7, SHA-256 `AB781980B80C385A7D0FF72467633A51333C4CF0499563907AE9D6C925EF759E`.
- **Progresso** — Nenhuma caixa marcada; total **10/87**. A meta MVP p95 ≤250 ms segue aberta. Evidência: [experimentos sintéticos de latência](evidence/synthetic_latency_profile_comparison_2026-12-06.md).

## Reteste físico da orientação — 2026-12-06

- **Fluxo** — EMEET S600L ligada somente por USB ao PC; PC → NX809J 0.9.7 → OBS, DirectShow MJPEG 1280×720@30, rotação 0°, SRT 30 ms por perna. Dois ensaios de 18 s confirmaram `PLAYING`, 6/6 hashes únicos, ~30 FPS, resolução 1280×720 e entrada/prévia/encoder/saída Android ativos.
- **Inspeção** — Uma amostra posterior ao aquecimento do fluxo, consultada localmente do OBS, mostrou o cenário e a pessoa na posição vertical. A inversão reportada pelo usuário não foi reproduzida; nenhum 180° foi aplicado. As transformações salvas nas coleções OBS disponíveis também não tinham rotação ou escala invertida.
- **Decisão** — Manter o padrão PC em 0°. Se o usuário ainda vê inversão, o próximo diagnóstico é observar a execução normal do agente PC e a fonte/canvas ativa, pois o teste de round-trip isolado não reproduziu o problema.
- **Privacidade/limites** — Não houve gravação de vídeo/áudio. Uma imagem PNG de inspeção ficou temporariamente em `%TEMP%`, não foi adicionada ao Git e sua remoção foi bloqueada pela revisão automática. Latência física não foi medida.
- **Progresso** — Nenhuma caixa marcada; total **10/87**.

## SPIKE-04 — Medição física de latência e análise do LocalSend — 2026-12-06

- **Topologia e build** — EMEET S600L ligada por USB somente ao PC; DirectShow/MJPEG 1280×720@30; NX809J/API 36 com Snapdragon Webcam Lab 0.9.7 (`versionCode=25`); SRT 30 ms nas duas pernas. O NX809J reportou Wi‑Fi 2462 MHz, canal 11 (2,4 GHz).
- **Medição** — O agente inseriu uma marca binária temporária depois de DirectShow e o PC correlacionou o ID e o relógio monotônico na volta. O harness aguardou entrada/saída ativas e o primeiro quadro retornado antes de cronometrar 30 s. Primeiro retorno: **6,6 s** após o lançamento do app. Foram pareados 914 IDs; FFmpeg decodificou 915 quadros em 30,41 s (~30,05 FPS), sem erros fatais. Idade pós-DirectShow: p50/p95 **297,3/328,0 ms** (n=914); janela estável de 8–24 s **302,9/326,0 ms** (n=479). Android reportou buffer do player p50/p95 127/207 ms e LoadControl 115/119 ms.
- **Diagnóstico de inicialização** — Desde `open_begin` da entrada SRT, caller conectado em 25 ms, primeiro pacote MPEG-TS em 105 ms, primeiro quadro decodificado em 160 ms, player reproduzindo em 175 ms e superfície do encoder/retorno aberto em 233 ms (retorno de `startStream` em 241 ms). O decoder `c2.qti.avc.decoder` não oferece o modo low-latency. Isso afasta a negociação inicial SRT, mas não explica os 6,6 s: ainda não registramos o primeiro access unit H.264 produzido pelo MediaCodec nem o instante em que o PC o recebe. O primeiro envio à superfície não prova que o pacote codificado já saiu.
- **Limites** — A idade começa após DirectShow; não inclui exposição nem captura do sensor antes desse filtro, OBS, display ou áudio. O ensaio não mediu a largura máxima da rede nem isolou jitter. Nenhum arquivo de imagem, vídeo ou áudio foi criado; apenas CSV e diagnósticos locais em `%TEMP%`.
- **LocalSend** — A especificação oficial descreve anúncios UDP multicast para descoberta e transferências de arquivo via REST HTTP(S). Isso não é um transporte contínuo de baixa latência; pode inspirar descoberta automática numa etapa separada. O fluxo de mídia já usa Wi‑Fi/SRT. Não foi adicionada dependência do LocalSend.
- **Decisão/progresso** — SRT permanece a referência até `SPIKE-02` comparar WebRTC ou ingestão com descarte de quadros. A meta p95 ≤250 ms e o início de 6,6 s não passaram; áudio sincronizado e estabilidade longa seguem abertos. Nenhuma caixa foi marcada; total **10/87**. Evidência: [medição física e método](evidence/s600l_android_0.9.7_physical_latency_2026-12-06.md). O harness mantém o NX809J acordado apenas enquanto carrega por USB e restaura a configuração original.

## Instrumentação de enlace SRT 0.9.8 — 2026-12-06

- **Implementação** — O app amostra a cada 1 s as estatísticas nativas de entrada e saída: taxa, banda estimada, RTT, contadores acumulados de perda/retransmissão/descarte e duração de fila. O log debug recebe eventos `srt_input_stats` e `srt_output_stats`; a tela mostra as mesmas métricas enquanto a sessão está ativa.
- **Variação temporal** — `rtt_variation_ewma_ms` é a média móvel exponencial da diferença absoluta entre amostras consecutivas de RTT SRT (intervalo nominal de 1 s). Como o RTT SRT já é suavizado, esse valor é somente um indicador de variação do RTT, não jitter de pacotes, latência unidirecional ou latência ponta a ponta.
- **Build/instalação** — `:app:assembleDebug` passou. `adb install -r -d` instalou a versão `0.9.8` (`versionCode=26`) no NX809J/API 36; SHA-256 do APK `ACB0FFD6CC77BCA9AF4C676833B63FC131F04B6FDAB53FA78A38ABC346F3DBC1`.
- **Validação pendente** — O pacote e a versão foram confirmados pelo ADB, mas o telefone estava bloqueado no momento da verificação. Nenhuma conexão sintética foi iniciada nesta etapa; ainda falta confirmar que ambas as direções produzem amostras no log e na interface. Nenhuma caixa do plano mudou; total **10/87**.

## Variação interquadros nos medidores do PC — 2026-12-06

- **Implementação** — `measure_synthetic_roundtrip_latency.ps1` e `measure_physical_camera_roundtrip.ps1` agora acrescentam ao CSV a variação absoluta da idade entre quadros consecutivos e sua EWMA de fator 1/16. A saída mostra p50/p95 da variação e EWMA final. A idade continua calculada no mesmo relógio monotônico do PC para origem e retorno.
- **Interpretação** — Mede variação de atraso quadro a quadro do pipeline completo; no ensaio físico, começa após DirectShow. Não é jitter de pacotes nem atribuição exclusiva à rede. Combine com RTT/perdas/retransmissões SRT de cada direção para localizar o gargalo.
- **Verificação local** — Os três arquivos PowerShell passaram pelo parser. A sequência determinística de idades 100, 104, 99 e 98 ms produziu variações 4, 5 e 1 ms e EWMA final 3,87 ms. Nenhuma sessão no telefone foi iniciada; ainda falta obter p50/p95 reais numa execução sintética e numa física.
- **Progresso** — Nenhuma caixa marcada; total **10/87**.

## Perfis de cor EGL no Android 0.9.9 — 2026-12-06

- **Implementação** — O compositor EGL aplica brilho, contraste e saturação na GPU. A UI permite Original (bypass de ajustes), Natural, Pouca luz, Estúdio e Manual; três controles manuais alteram o shader durante a sessão. Prévia e encoder usam o mesmo programa EGL. A webcam externa continua conectada por USB somente ao PC.
- **Build/instalação** — `:app:assembleDebug` passou. `adb install -r -d` instalou `versionName=0.9.9`, `versionCode=27` no NX809J/API 36. SHA-256 do APK: `67C386717A4DDC127D10FA2A972C836928BBD5D4784D95369EEDA837C4B7E21D`.
- **Validação pendente** — O telefone estava bloqueado após a instalação. Não foi aberta a interface nem iniciada uma sessão; logo, não há confirmação visual dos controles, da imagem de cada preset, da correspondência prévia/OBS, nem de custo térmico. Os valores dos presets ainda são heurísticos.
- **Progresso** — Nenhuma caixa marcada; total **10/87**. `IMG-01` e `IMG-02` seguem abertos até os critérios visuais/A-B serem observados.

## Estado do enlace Wi‑Fi antes de nova medição — 2026-12-06

- **Leitura ADB** — NX809J associado a 5745 MHz (5 GHz), 802.11ac, TX/RX informados 866/585 Mb/s, RSSI −25 dBm. A tela estava bloqueada; nenhuma sessão SRT/webcam foi iniciada.
- **Limite** — Link rate é negociação do rádio, não throughput efetivo da LAN. Não mede latência, jitter, perda ou capacidade máxima. SSID, BSSID, IP e MAC foram omitidos.
- **Próxima comparação** — Repetir a mesma medição física de idade de quadro com a S600L conectada somente ao PC e o telefone nesta banda; comparar p50/p95, variação interquadros e estatísticas SRT às evidências de 2,4 GHz. [Estado e procedimento](evidence/nx809j_wifi_link_probe_2026-12-06.md).
- **Progresso** — Nenhuma caixa marcada; total **10/87**.

## Controle de gamma EGL no Android 0.10.0 — 2026-12-06

- **Implementação** — O Manual agora expõe gamma de 0,50 a 2,00 em passos de 0,01. O valor aparece no estado do perfil e nos eventos de diagnóstico. O shader aplica a curva depois de brilho, contraste e saturação. Gamma 1,00 é neutro; o preset Pouca luz usa 1,15. Original mantém bypass integral.
- **Build/instalação** — `:app:assembleDebug` passou. `adb install -r -d` retornou `Success` no NX809J/API 36; `dumpsys package` confirmou `versionName=0.10.0`, `versionCode=28`. APK SHA-256: `4B627DFB6B981844A08304F47D087091BD0D92A8E08B7E41632B3CC872A2D9E3`.
- **Privacidade/topologia** — A webcam externa não foi conectada ao smartphone. O telefone estava bloqueado; não houve abertura do app, captura de vídeo ou sessão de rede. O APK segue sem permissão `CAMERA`.
- **Limitações** — Não foi possível validar visualmente slider/presets, retorno no OBS, estabilidade durante streaming ou custo GPU/térmico. Nenhuma tarefa do plano foi marcada; total **10/87**.

## Descoberta multicast PC → NX809J no Android 0.10.1 — 2026-12-06

- **Implementação** — `pc_agent.ps1` anuncia serviço, porta SRT, latência e modo de vídeo em UDP multicast `239.255.42.99:39710` a cada segundo para os modos `synthetic` e `camera` com listener. A app escuta só enquanto está em primeiro plano, valida versão/role/campos e IP privado, remove anúncios vencidos em 5 s e preenche os endpoints quando há um agente único; com vários, exibe seleção. Conectar continua sendo ação explícita. `-DisableDiscovery` desativa o beacon.
- **Build/instalação** — `:app:assembleDebug` passou e o parser PowerShell aceitou `tools/pc_agent.ps1`. Um primeiro APK 0.10.1 (`versionCode=29`, SHA-256 `745880A591BDE69D5F7B45023761C61F5EB5924287CADB81913AA35F28403BE7`) foi instalado. A substituição pelo APK final de mesmo versionCode, SHA-256 `7929D66D056E83D63F8438B42575DDA9B291EC8B7E27CBC94E55756934FDEA97`, falhou com “Requested internal only, but not enough space”; `/data` tinha 613 MiB disponíveis. O pacote no NX809J continua em `versionName=0.10.1`, `versionCode=29`, mas é o primeiro APK dessa versão.
- **Limites de validação** — O telefone estava bloqueado (`mDreamingLockscreen=true`); não foi aberto o app, verificada a recepção multicast, iniciado SRT, usada a webcam ou medido jitter/latência. Não apagamos dados/cache. Multicast pode ser filtrado pelo Wi‑Fi; entrada manual permanece possível. Nenhuma caixa foi marcada; total **10/87**.

## Reteste de captura PC da S600L em 1080p60 — 2026-12-06

- **Procedimento** — DirectShow abriu `EMEET SmartCam S600L` por seu ID local hasheado e solicitou MJPEG 1920×1080@60. FFmpeg decodificou por 8 s e descartou a saída no muxer `null`; nenhum arquivo de mídia foi criado.
- **Resultado** — O modo negociado foi MJPEG 1920×1080, 60 FPS. Foram processados **481 quadros em 8,01 s** (aprox. 60 FPS), sem erro e em tempo real.
- **Escopo** — Confirma apenas captura/decodificação da webcam no PC. Não iniciou o agente SRT, não enviou quadros ao NX809J/OBS e não valida o encode do produto, latência ou estabilidade longa. A S600L permaneceu conectada somente ao PC.
- **Progresso** — `WIN-04` e validação ponta a ponta continuam abertas; nenhuma caixa foi marcada. Total permanece **10/87**. Evidência: [sondagem/capturas S600L](evidence/s600l_pc_capture_probe_2026-12-06.md).

## Preservar FPS da entrada na saída SRT Android — 0.10.2 — 2026-12-06

- **Implementação** — O app lê `Format.frameRate` do formato selecionado pelo Media3 e configura o encoder StreamPack com essa taxa, limitada a 60 FPS. Se o formato não informar taxa, usa o FPS medido na ponte EGL; enquanto ambos estiverem indisponíveis, o início da saída aguarda. A tela distingue FPS declarado da fonte, FPS decodificado e FPS configurado para a saída. Mudança de taxa durante uma sessão agenda a reconexão do retorno.
- **Build** — `:app:assembleDebug` passou para `versionName=0.10.2`, `versionCode=30`. APK SHA-256 `43FF07B161047E993C6ABCF4C9CD5797E636FC8E76D1CE6D87C218611A67B1B1` (24.917.721 bytes).
- **Instalação/validação** — `adb install -r -d` falhou antes de criar sessão: `Requested internal only, but not enough space`. O ADB reportou 572 MiB livres em `/data`; o NX809J permanece em 0.10.1/code 29. Dados e cache do app não foram removidos. A configuração em 60 FPS ainda precisa ser validada no telefone e no OBS.
- **Progresso** — Nenhuma caixa marcada; total permanece **10/87**. `HW-05` e validação ponta a ponta continuam abertas.

## Cadência dos quadros recebidos no Android — 0.10.3 — 2026-12-06

- **Implementação** — A ponte EGL calcula, por janela de aproximadamente 1 s, a diferença absoluta entre o intervalo de chegada de quadros decodificados e o intervalo de seus PTS (`|Δ chegada − Δ PTS|`). A interface e `srt_diagnostics.log` exibem p50/p95/p99, separados do tempo de atualização da textura e das submissões EGL. A amostra é limitada a 256 valores e descarta intervalos inválidos ou maiores que 2 s.
- **Interpretação** — Mede variação de cadência depois do player/decoder. Inclui fila do player, escalonamento e decodificação; não isola jitter de pacotes nem latência unidirecional da rede. Compare com perdas/retransmissões/RTT SRT e com a variação da idade de quadro que o agente Windows mede no retorno. O catch-up do player pode alterar a cadência observada.
- **Build** — `:app:assembleDebug` passou para `versionName=0.10.3`, `versionCode=31`. APK SHA-256 `49ECF08230399C866C6E82DAEFAA961BEB1F173EC36A09025A35E0A617F0E9BD` (24.789.567 bytes).
- **Validação na primeira tentativa** — Nenhum fluxo foi iniciado e a atualização 0.10.2 havia falhado por espaço. A build 0.10.3 foi instalada depois, conforme a seção seguinte; a leitura de cadência ainda não foi observada em runtime. Dados e cache não foram apagados.
- **Progresso** — Nenhuma caixa foi marcada; total permanece **10/87**. A métrica de rede e o fluxo ponta a ponta seguem sem nova validação física.

## Instalação do Android 0.10.3 no NX809J — 2026-12-06

- **Instalação** — `adb install -r -d app/build/outputs/apk/debug/app-debug.apk` retornou `Success`. `dumpsys package` confirmou `versionName=0.10.3`, `versionCode=31`; o pacote substituiu a versão anterior sem limpar dados/cache.
- **Estado do aparelho** — A tela continua bloqueada (`NotificationShade`, `mDreamingLockscreen=true`). Não iniciei o app nem abri sessão SRT/webcam; portanto a nova métrica de cadência ainda não foi observada em runtime. O telefone agora tem a build 0.10.3 instalada.
- **Progresso** — Nenhuma caixa foi marcada; total permanece **10/87**.

## Codificadores H.264 do PC em 1080p60 — 2026-12-06

- **Implementação** — `pc_agent.ps1`, `obs_synthetic_roundtrip.ps1` e `measure_physical_camera_roundtrip.ps1` aceitam `-VideoEncoder auto|libx264|h264_amf|h264_mf`. `auto` preserva a escolha anterior: libx264 primeiro, Media Foundation como alternativa. AMF é selecionável em hosts/FFmpeg compatíveis. Corrigido também o argumento `-profile:v main`, que `h264_mf` rejeita.
- **Ensaio PC local** — EMEET S600L ligada somente ao PC, DirectShow MJPEG 1920×1080@60, FFmpeg 9.1, cerca de 8 s por encoder, H.264 a 1,8 Mbit/s, saída descartada em `null`. x264: 481 quadros/~60 FPS, speed 1,01×, CPU 13,359 s, RSS 242.988 KiB. AMD AMF: 481 quadros/~60 FPS, speed 1,00×, CPU 7,485 s, RSS 125.500 KiB. Media Foundation software: 481 quadros/~60 FPS, speed 1,00×, CPU 18,906 s, RSS 746.612 KiB. Forçar `h264_mf -hw_encoding 1` falhou antes do primeiro quadro.
- **Decisão/limites** — AMF reduz custo de CPU e memória nesta captura curta, mas a execução não mediu latência, qualidade/cor, rede, SRT, telefone nem OBS. AMF permanece opt-in e `auto` não mudou. Nenhum arquivo de mídia foi salvo. Evidência: [benchmark e método](evidence/s600l_encoder_benchmark_2026-12-06.md).
- **Progresso** — Nenhuma caixa foi marcada; total permanece **10/87**.

## SRT local PC→PC usando AMF — 2026-12-06

- **Configuração** — Fonte sintética 1280×720@30 por `pc_agent.ps1`, `-VideoEncoder h264_amf`, caller para listener SRT em `127.0.0.1:39719`, latência 30 ms. Receptor FFmpeg decodificou H.264 e descartou a saída em `null`, sem `+nobuffer`. Duração configurada: 10 s.
- **Resultado** — O agente codificou 299 quadros MPEG-TS/H.264 (~30 FPS; ~1,8 Mbit/s); o receptor reportou 298 quadros H.264 1280×720 e ambos terminaram com exit code 0. Ao fechar o caller, o receptor registrou `I/O error` na leitura final de SRT e concluiu normalmente; o evento ocorreu depois do fluxo, não durante a janela de envio.
- **Limites** — O ensaio é local PC→PC e sintético; não inclui câmera, Wi‑Fi, telefone, compositor Android ou OBS. A variante do receptor com `+nobuffer` usada numa primeira tentativa ignorou o começo do TS e decodificou somente 118 quadros; ela foi descartada para esta validação. Nenhum arquivo de mídia foi salvo.
- **Evidência** — [método e resultados dos encoders](evidence/s600l_encoder_benchmark_2026-12-06.md).
- **Progresso** — Nenhuma caixa foi marcada; total permanece **10/87**.

## Spike MediaMTX SRT→WHEP em loopback — 2026-12-06

- **Ferramenta** — `tools/mediamtx_whep_spike.ps1`; MediaMTX v1.22.1 Windows AMD64. O script validou SHA-256 `6E089BAB90E6BC95AC1493665935C27C6F0C317DF085785F14ED704C366B80A2` e a configuração do servidor antes de iniciar. SRT e WebRTC/ICE ficaram restritos a loopback; MoQ e serviços não usados foram desativados. Nenhuma regra de Firewall foi criada.
- **Procedimento** — Fonte sintética 1280×720@30, FFmpeg/libx264, SRT MPEG-TS em `streamid=publish:spike`, 30 ms solicitados, 60 s. Leitor WebRTC da página MediaMTX no navegador do mesmo PC acessou WHEP.
- **Resultado** — O agente publicou 1.799 quadros em 60 s (~30 FPS); MediaMTX registrou a trilha H.264 online e a sessão WebRTC estabelecida por ICE UDP em loopback. O navegador apresentou 1280×720; antes do encerramento da sessão, `getVideoPlaybackQuality()` reportou 1.379 quadros apresentados, 1 descartado e 0 corrompidos. O navegador tentou ler antes de o publicador estar pronto; conectou após a trilha aparecer.
- **Limites** — Loopback e navegador no PC; não mede Wi‑Fi, telefone, EGL, idade/latência, retorno OBS, encode Android ou câmera física. A evidência só valida a ponte de transporte no PC. Nenhum arquivo de mídia foi gravado. `SPIKE-02` permanece aberto.
- **Evidência** — [auditoria e execução MediaMTX/WHEP](evidence/webrtc_transport_spike_2026-12-06.md).
- **Progresso** — Nenhuma caixa foi marcada; total permanece **10/87**.

## Latência e variação SRT no NX809J 0.10.3 — 2026-12-06

- **Medição** — O telefone estava desbloqueado e em Wi‑Fi 5 GHz (5745 MHz/canal 149; RSSI −26 dBm; link rate negociado 866 Mb/s). A EMEET S600L ficou conectada por USB somente ao PC. Todos os fluxos usaram SRT a 30 ms solicitados por perna e 1280×720/30; a janela sintética e a física começou no primeiro quadro de retorno. O link rate é taxa negociada, não throughput medido.
- **Round-trip físico 1** — 910 IDs únicos pareados em 30 s (~29,81 FPS); idade pós-DirectShow p50/p95 **306,8/424,2 ms**, máximo 509,3 ms; variação absoluta da idade p50/p95 **3,32/24,01 ms**. RTT SRT p50/p95: entrada 4,82/20,77 ms, saída 4,65/8,74 ms. Filas SRT p50/p95: entrada 3/16 ms, saída 1/1 ms. O player ficou em p50/p95 117/232 ms; LoadControl 112/118 ms. Perdas/retransmissões/descartes: zero.
- **Round-trip físico 2** — 932 IDs únicos em 30 s (~29,42 FPS); idade p50/p95 **310,3/625,2 ms**, máximo 912,5 ms; variação absoluta da idade p50/p95 **8,94/53,07 ms**. RTT SRT p50/p95: entrada 5,43/38,13 ms, saída 5,80/42,51 ms. Filas SRT no ensaio completo: p50/p95 entrada 8/58 ms e saída 1/1 ms; em janelas tardias, máximo 226 ms na entrada e 67 ms na saída. O player ficou em p50/p95 138/463 ms; LoadControl 116/119 ms. Perdas/retransmissões/descartes: zero. A idade ficou perto de 300 ms nos primeiros 20 s e aumentou depois; a associação temporal das estatísticas de SRT é aproximada pelo primeiro quadro enviado ao encoder.
- **Controle sintético 30 s** — 916 IDs únicos; idade p50/p95 **310,5/329,6 ms**, máximo 594,0 ms (um outlier); variação absoluta p50/p95 **4,81/24,74 ms**. RTT p50/p95: entrada 5,30/9,95 ms, saída 6,21/10,83 ms. Perdas/retransmissões/descartes: zero. O p95 do player foi 417 ms, enquanto os p95 das janelas de idade entre 4 e 32 s ficaram entre 314,3 e 334,9 ms.
- **Interpretação** — A captura física 2 mostrou surtos de RTT/fila SRT e buffer do player durante o aumento da idade, sem perda de pacotes. O sintético não reproduziu um aumento sustentado semelhante em 30 s; o maior atraso físico não pode ser atribuído apenas à webcam ou apenas ao Wi‑Fi com estes ensaios. A fila progressiva do Media3 continua sem live edge dinâmico (`live=true`, `dynamic=false`). A variação absoluta da idade é atraso variável do pipeline completo, não jitter exclusivo da rede. O EWMA de RTT usa amostras suavizadas de 1 s e não mede jitter de pacotes; no ensaio físico 2, o primeiro RTT de entrada foi 100 ms e contaminou temporariamente o EWMA de partida.
- **Harnesses** — `measure_physical_camera_roundtrip.ps1` passou a ser compatível com Windows PowerShell 5.1 (UTF‑8 com BOM e quoting pelo `ProcessStartInfo.Arguments`). O medidor sintético agora espera o primeiro quadro de retorno e mantém a fonte ativa durante toda a janela solicitada. Ambos exportam amostras SRT por direção em `srt_link_samples.csv`. Os logs/CSVs permaneceram em `%TEMP%`; não foram gravados quadros, áudio ou tela. A configuração `stay_on_while_plugged_in` foi restaurada.
- **Progresso** — A meta p95 ≤250 ms não passou. Nenhuma tarefa do plano foi marcada; total **10/87**. Ver [resultados completos e método](evidence/srt_latency_jitter_nx809j_0.10.3_2026-12-06.md).

## Entrada RTSP experimental no Android 0.10.4 — 2026-12-06

- **Build** — O Android 0.10.4 (`versionCode=32`) acrescenta `media3-exoplayer-rtsp:1.11.1`, força RTP sobre TCP para essa entrada e mantém SRT como padrão. O build debug passou e foi instalado no NX809J sem apagar dados. SHA-256 do APK debug: `1DCFA2A997756737C41ED70759A7ACC32CD6DCC0D1E54CA35ABD7419557920E7`.
- **Procedimento** — Comparação sintética de vídeo 1280×720@30; a câmera física não participou. Em todas as rotas, o Android retornou vídeo por SRT ao receptor PC. Foram feitas três janelas SRT diretas e duas janelas RTSP de 30 s, após o primeiro quadro retornado, com latência de saída SRT solicitada em 30 ms. A entrada RTSP/RTP-TCP foi publicada pelo MediaMTX 1.22.1 a partir de um emissor SRT sintético. Os marcadores de origem/retorno medem idade ponta a ponta do pipeline sintético no mesmo PC; não isolam rede nem decoder.
- **Resultados SRT** — 1) n=907, idade p50/p95 **298,4/324,5 ms**, RTT SRT entrada/saída p95 **7,88/7,53 ms**, buffer do player p95 **440 ms**, sem perdas. 2) n=943, **415,4/447,8 ms**, RTT p95 **25,79/26,55 ms**, filas p95 entrada/saída **16/67 ms**, buffer p95 **355 ms**; houve cinco incrementos no contador de perda de entrada. 3) n=907, **312,2/330,9 ms**, RTT p95 **5,93/6,74 ms**, filas p95 **14/1 ms**, buffer p95 **342 ms**, sem perdas. A execução com p95 447,8 ms foi preservada para mostrar a variação observada.
- **Resultados RTSP** — 1) n=909, idade p50/p95 **296,9/368,9 ms**, RTT SRT da saída p95 **10,80 ms**, fila de saída p95 **7 ms**, sem perdas de saída, buffer do player p95 **630 ms**. 2) n=914, **295,2/371,3 ms**, RTT de saída p95 **5,61 ms**, fila p95 **1 ms**, sem perdas de saída, buffer do player p95 **643 ms**. O Media3 não expõe ao app os contadores de perda/retransmissão RTP dessa entrada.
- **Interoperabilidade SDP** — O SDP padrão do MediaMTX contém uma linha `s=` com espaço em branco que o parser Media3 desta versão rejeitou como `Malformed SDP line`. O harness usa um proxy TCP local que substitui apenas esse nome de sessão por `SnapdragonWebcamLab`, recalcula `Content-Length` e encaminha RTP intercalado sem alteração. Com esse ajuste, o app decodificou a entrada RTSP e retornou quadros. A dependência de normalização limita este resultado: ele não demonstra interoperabilidade direta com o SDP padrão do MediaMTX sem o proxy.
- **Decisão** — O p50 RTSP foi semelhante ou ligeiramente menor, mas seu p95 ficou **38,0–46,8 ms acima** das duas execuções SRT estáveis, e o buffer p95 foi maior. A execução SRT variável também mostra que a LAN e o player precisam de mais observações; não foi removida da série. RTSP permanece experimental e não substitui SRT. A meta ponta a ponta p95 ≤250 ms continua sem passar; `SPIKE-02` e critérios de estabilidade permanecem abertos.
- **LocalSend** — A decisão de transporte não altera a arquitetura de descoberta: o padrão de descoberta UDP multicast pode inspirar/validar pareamento PC↔telefone, enquanto a transferência REST HTTP(S) de arquivos não transporta o fluxo contínuo de quadros. SRT permanece no caminho de mídia.
- **Privacidade/limites** — Nenhuma webcam física, áudio, tela ou arquivo de vídeo foi capturado. O harness guardou apenas logs e CSVs de diagnóstico em diretório temporário local e encerrou emissor, MediaMTX, proxy e receptor ao terminar. Nenhuma tarefa foi marcada; total **10/87**.
- **Evidência detalhada** — [método, dados completos e decisão](evidence/rtsp_media3_input_comparison_0.10.4_2026-12-06.md).

## Round-trip físico S600L no Android 0.10.4 — 2026-12-06

- **Configuração** — EMEET S600L conectada por USB somente ao PC; NX809J desbloqueado com Android 0.10.4 instalado. Captura DirectShow 1280×720@30, encoder `auto`, rotação PC 0°, entrada e retorno SRT com 30 ms solicitados por perna. O app recebeu entrada em 1280×720, iniciou saída e o receptor Windows decodificou H.264.
- **Build** — `:app:assembleDebug` e `:app:assembleRelease` passaram; o round-trip usou o APK debug 0.10.4. O APK release é gerado sem assinatura de distribuição (`app-release-unsigned.apk`, 21.499.792 bytes, SHA-256 `25D55839B063375CE6BFF35E071ED2B29437855C94D01F08B82BE891322BC6E4`).
- **Resultado** — Primeiro quadro retornado 7,9 s após iniciar o app. A janela gerou 914 quadros no receptor em 30,53 s (~29,90 FPS); 913 IDs únicos foram pareados entre origem e retorno. Idade pós-DirectShow p50/p95 **295,6/445,3 ms**, mínimo 265,7 ms e máximo 466,3 ms. Variação absoluta interquadros da idade p50/p95 **1,86/18,67 ms**; EWMA final 9,62 ms. A meta p95 ≤250 ms não passou.
- **Variação ao longo da janela** — Idade p50/p95: 0–4 s **305,9/321,4 ms**; 4–8 s **293,0/308,0 ms**; 8–12 s **292,3/307,1 ms**; 12–16 s **294,4/310,3 ms**; 16–20 s **293,3/310,6 ms**; 20–24 s **291,7/425,8 ms**; 24–28 s **439,5/449,7 ms**; 28–32 s **338,8/398,3 ms**. A janela estável 8–24 s ficou em p50/p95 **292,9/312,0 ms**; o aumento ocorreu perto do fim e começou a ceder na última janela.
- **Telemetria de transporte e player** — RTT SRT p50/p95: entrada **4,73/5,16 ms**, saída **4,68/5,04 ms**. Filas p50/p95: entrada **8/13 ms**, saída **1/2 ms**. Incrementos de perdas, retransmissões e descartes: **0/0/0** em ambas as direções. Buffer reportado pelo player Android p50/p95 **121/263 ms**; LoadControl **114/119 ms**. A elevação da idade não coincidiu com aumento sustentado de RTT/fila ou perdas; amostras de buffer do player atingiram 236–252 ms próximo da janela de maior idade. Os relógios/intervalos são diferentes e a associação é aproximada; isso sugere examinar buffering/decodificação, mas não estabelece causalidade.
- **Integridade/privacidade** — Zero retries iniciais de conexão e zero diagnósticos fatais do player/output/FFmpeg; saída H.264 na resolução solicitada. O recorte do contador de quadros foi processado em memória. Nenhum arquivo de mídia, áudio ou tela foi gravado; logs e CSVs de diagnóstico ficaram em `%TEMP%`. `stay_on_while_plugged_in` foi restaurado para `0`.
- **Próxima investigação** — Correlacionar, numa mesma base monotônica, cada quadro com chegada do player, buffer, submissão EGL e encode/retorno. Manter a meta p95 ≤250 ms e `SPIKE-02` abertos; nenhuma tarefa do plano foi marcada, total **10/87**.
- **Evidência detalhada** — [dados, limites e interpretação](evidence/s600l_android_0.10.4_physical_latency_2026-12-06.md).

## Seleção de interface para descoberta multicast — Android 0.10.5 — 2026-12-06

- **Implementação** — O receptor consulta a rede ativa com `ConnectivityManager`, obtém o nome da interface de `LinkProperties`, define essa `NetworkInterface` no `MulticastSocket` e usa `joinGroup(SocketAddress, NetworkInterface)`. Ao abrir, registra grupo/porta/interface; registra também o primeiro datagrama recebido. Adicionada a permissão normal `ACCESS_NETWORK_STATE`. SRT continua sendo a mídia; a mudança afeta somente descoberta.
- **Build/instalação** — `:app:assembleDebug` passou. `adb install -r` retornou `Success`; `dumpsys package` confirmou `versionName=0.10.5`, `versionCode=33`. APK debug SHA-256 `FF7513A90FF816B8EC73419CFC4ECFC3B6FF85FDA9ADCA723864BBDD3250FB57` (24.937.023 bytes).
- **Observação anterior** — No APK 0.10.4, o PC informou que o beacon estava ativo; o Android manteve um socket UDP em `39710` e `MulticastLock`, mas a interface continuou mostrando “Nenhum agente detectado”. Um snapshot de estatísticas Wi‑Fi mostrava `ipv4RxMulticast=0`. Não houve captura independente do pacote no enlace, então não dá para atribuir a falha à interface Android, ao sender do PC ou ao roteador/AP.
- **Validação 0.10.5** — Depois da instalação, o app ficou sob `NotificationShade`; o estado lido foi `mDreamingLockscreen=true`, `Dozing`, sem o socket/lock ativo. Não contornei o bloqueio. Portanto, o build/instalação passaram, mas a correção multicast não foi validada em runtime. O teste não iniciou conexão SRT nem usou a webcam.
- **Probe sem mídia** — `tools/pc_discovery_probe.ps1 -PcAddress <IPv4 privado> -DurationSeconds 8` envia o mesmo esquema por multicast sem FFmpeg ou listener SRT. Ele foi adicionado para repetir a validação sem depender do timeout de um caller; ainda não foi executado contra o NX809J porque a tela estava bloqueada.
- **Progresso** — A descoberta automática permanece sem comprovação ponta a ponta e o fluxo manual continua disponível. Nenhuma caixa do plano foi marcada; total **10/87**.

## Enumeração do endpoint de áudio S600L no Windows — 2026-12-06

- **Dispositivo** — FFmpeg 9.1/DirectShow listou `Microfone (EMEET SmartCam S600L)` como entrada de áudio, separado de `EMEET Virtual Audio (EMEET Virtual Camera)` e do microfone-array AMD.
- **Formatos anunciados** — PCM: 16 bits, mono/estéreo em 8, 11,025, 22,05, 32, 44,1, 48 e 96 kHz; 8 bits, mono/estéreo em 8, 11,025, 22,05 e 44,1 kHz.
- **Procedimento/privacidade** — `ffmpeg -list_devices true -f dshow -i dummy` enumerou dispositivos; `ffmpeg -list_options true -f dshow -i 'audio=Microfone (EMEET SmartCam S600L)'` enumerou media types. A consulta terminou com a mensagem esperada de que não abriu uma sessão de input; não houve captura, amostragem, reprodução nem arquivo de áudio.
- **Limites/progresso** — Isso confirma um endpoint DirectShow com nome da S600L e formatos anunciados, mas não mede a taxa efetiva negociada, timestamps, operação prolongada ou sincronismo com o vídeo. A rota permanece indecisa; `WIN-07` e `SPIKE-06` continuam abertas. Nenhuma tarefa foi marcada; total **10/87**.
- **Evidência detalhada** — [método, formatos e próximos passos](evidence/s600l_audio_endpoint_enumeration_2026-12-06.md).
- **Referências** — A API Android permite ingressar no grupo especificando uma `NetworkInterface` e documenta a consulta de `LinkProperties`: [MulticastSocket](https://developer.android.com/reference/java/net/MulticastSocket#joinGroup%28java.net.SocketAddress%2Cjava.net.NetworkInterface%29), [ConnectivityManager](https://developer.android.com/reference/android/net/ConnectivityManager#getLinkProperties%28android.net.Network%29).

## Correlação temporal dos diagnósticos Android e idade dos quadros — 2026-12-06

- **Implementação** — Os medidores sintético e físico calibram o epoch do NX809J contra QPC do PC em sete consultas num shell ADB persistente, antes e depois da janela. A amostra de menor RTT define o mapeamento e a incerteza estimada. O CSV local `android_pc_clock_correlation.csv` relaciona buffer do player, eventos SRT e `frame_timing` a p50/p95 da idade dos quadros numa janela de ±1 s.
- **Verificação do parser** — PowerShell 5.1 analisou `frame_latency_metrics.ps1`, `measure_synthetic_roundtrip_latency.ps1` e `measure_physical_camera_roundtrip.ps1`; `git diff --check` passou. Um smoke test local com quatro linhas artificiais conferiu buffer do player, estatísticas SRT de entrada/saída, `frame_timing` e p50 de uma janela de idade conhecida. Não iniciou vídeo.
- **Sonda ADB** — Duas calibrações somente de relógio, sete consultas cada, selecionaram RTTs de 28,84 ms e 28,58 ms (incerteza estimada ±15,42 ms e ±15,29 ms). O NX809J estava conectado por ADB; não iniciei app, stream ou câmera e não alterei o aparelho.
- **Limites/progresso** — A sonda não prova que a correlação continue precisa durante streaming, não identifica causalidade e não mede exposição do sensor ou apresentação no monitor OBS. Nenhuma tarefa foi marcada; total **10/87**. Validar o CSV primeiro com fonte sintética no próximo ensaio desbloqueado e depois repetir com a S600L conectada somente ao PC.
- **Evidência detalhada** — [método, verificações e limitações](evidence/android_pc_clock_correlation_2026-12-06.md).

## Instrumentação da latência SRT negociada — Android 0.10.6 — 2026-12-06

- **Auditoria** — A URL de entrada pede 30 ms. No `srtdroid` 1.10.1, `latency=30000` µs vira 30 ms; `SrtUrl` aplica `TRANSTYPE=LIVE` antes de `SockOpt.LATENCY`, opção que configura `RCVLATENCY` e `PEERLATENCY`. Portanto, a configuração já não deixa o default de 120 ms simplesmente sem override. O valor negociado ainda precisava ser lido no socket para confirmar o handshake de cada sessão.
- **Implementação** — Depois da conexão, o app registra `requested_latency_ms`, `negotiated_receiver_latency_ms` e `negotiated_peer_latency_ms`. As estatísticas/UI agora mostram `tsbpd_delay_ms` (`msRcvTsbPdDelay`/`msSndTsbPdDelay`) em separado de `buffer_ms`, além dos demais indicadores SRT. Nenhum parâmetro de transporte foi alterado.
- **Build/instalação** — `:app:assembleDebug` passou para `versionName=0.10.6`, `versionCode=34`; APK de 24.937.023 bytes, SHA-256 `D56B25B4F9BCCA494EF24003CB8B5FE002CA97B86BDA4D14177E73E9B6C604B4`. `adb install -r -d` retornou `Success`; `dumpsys package` confirmou a versão. Só os avisos preexistentes de depreciação de `statusBarColor`/`navigationBarColor` foram emitidos.
- **Limites** — O NX809J permaneceu em `NotificationShade`, `mDreamingLockscreen=true`, `Dozing`; o app não foi aberto e nenhum stream, webcam, áudio ou captura foi iniciado. Assim, a implementação compila e foi instalada, mas os valores negociados/TSBPD ainda precisam ser confirmados dinamicamente após desbloqueio. A câmera externa continua conectada somente ao PC.
- **Progresso** — Nenhuma caixa foi marcada; total permanece **10/87**. O teste seguinte deve usar primeiro fonte sintética para comparar pedido, valores negociados, TSBPD, fila SRT, buffer do player e idade dos quadros no CSV correlacionado.
- **Evidência detalhada** — [auditoria do protocolo e interpretação das novas métricas](evidence/srt_negotiated_latency_2026-12-06.md).

## Harness das métricas SRT negociadas — 2026-12-06

- **Implementação** — `frame_latency_metrics.ps1` agora classifica o evento de conexão como `srt_input_connection` e exporta latência pedida, latências de recepção/peer, TSBPD e fila como colunas estruturadas em `android_pc_clock_correlation.csv`. `srt_link_samples.csv` inclui `TsbpdDelayMs`, e o resumo exibe p50/p95 do atraso TSBPD. O resumo tolera uma sessão curta sem amostras suficientes para a variação EWMA.
- **Smoke test sintético** — Windows PowerShell 5.1 executou eventos artificiais de conexão e estatística SRT, produzindo duas linhas correlacionadas e uma amostra de entrada. As asserções confirmaram pedido/recepção/peer em 30 ms, TSBPD em 30 ms, fila em 8 ms e idade próxima de 240 ms; o CSV do resumo também preservou TSBPD. A leitura UTF-8 do script foi mantida compatível com PowerShell 5.1. Nenhum APK, stream, telefone, webcam, áudio ou mídia foi usado.
- **Limites/progresso** — O parser foi exercitado com campos conhecidos; a nova telemetria ainda precisa ser confirmada num stream sintético real pelo NX809J. Nenhuma caixa foi marcada; total permanece **10/87**.
- **Evidência detalhada** — [protocolo, campos e interpretação](evidence/srt_negotiated_latency_2026-12-06.md).

## Sessão Android visível — Android 0.10.7 — 2026-12-06

- **Implementação** — A Activity chama `FLAG_KEEP_SCREEN_ON` enquanto entrada ou retorno está solicitado. A flag é removida ao desconectar, ao falhar a inicialização e quando a sequência de reconexões se esgota. A documentação Android limita o efeito à janela visível; não foi implementado serviço de foreground.
- **Build/instalação** — `:app:assembleDebug` passou para `versionName=0.10.7`, `versionCode=35`. APK de 24.937.015 bytes, SHA-256 `482B531C9DC94543818847E8EF83D8C0E2584463FB96EF84E4D77EF7DFA9EFD6`. `adb install -r -d` retornou `Success`; `dumpsys package` confirmou `versionCode=35`, `versionName=0.10.7`.
- **Limites** — Na leitura após instalar, o NX809J estava em `NotificationShade`, `mDreamingLockscreen=true`; o app não foi aberto. Não houve sessão SRT, processamento, câmera, áudio nem medição de latência. A webcam física permanece conectada somente ao PC. A execução com a tela visível e o teste da flag seguem pendentes.
- **Progresso** — Nenhuma caixa foi marcada; total permanece **10/87**.
- **Evidência detalhada** — [mudança, build e limites](evidence/android_visible_session_0.10.7_2026-12-06.md).

# Aquisição reprodutível dos modelos faciais offline — 2026-12-06

- **Aquisição e integridade** — `tools/fetch_face_landmarker_models.ps1` baixou o bundle oficial Face Landmarker float16/1 e validou tamanho e SHA-256 do bundle, os quatro nomes de membro e bytes/hashes dos quatro arquivos. Extraiu somente `face_detector.tflite`, `face_landmarks_detector.tflite` e `face_blendshapes.tflite`; o metadata geométrico foi verificado, mas não extraído. A segunda execução confirmou idempotência e preservou os mesmos hashes.
- **Licença e conteúdo** — Os avisos associam cada peso ao cartão oficial e Apache 2.0. `LICENSE-2.0.txt` foi comparado com o texto publicado pela Apache, com igualdade após normalização de quebra de linha. O manifesto registra URL, tamanho/hash do bundle e tamanho/hash dos três pesos.
- **Escopo** — Os pesos ficam fora de `app/src/main/assets`; não foram compilados no APK nem carregados em runtime. Não houve inferência, uso de imagem/rosto, webcam, stream, app ou telefone. Nenhuma tarefa foi marcada; `FACE-01` segue aberta e o total permanece **10/87**.
- **Evidência detalhada** — [aquisição, proveniência e gates restantes](evidence/offline_face_models_runtime_audit_2026-12-06.md).

## Inspeção de tensores dos modelos faciais — 2026-12-06

- **Ferramenta** — `tools/inspect_tflite_models.py`, com `tflite==2.18.0` e `flatbuffers==25.12.19`, verificou os hashes do manifesto antes de ler os FlatBuffers. O relatório identificou entradas/saídas e contou operadores, sem carregar modelo num runtime nem executar inferência.
- **Resultado** — Detector: entrada 128×128 RGB, 896 regressões × 16 e 896 scores (164 operadores). Landmarks: entrada 256×256 RGB, saída de 1.434 números (478 pontos × XYZ) e dois tensores auxiliares (471 operadores). Blendshapes: entrada 146×2 e 52 saídas (182 operadores). Os três grafos usam apenas operadores built-in; os detalhes estão na auditoria vinculada.
- **Limites** — Isto não valida âncoras, ROI, normalização, semântica dos tensores auxiliares, delegate, latência ou compatibilidade no Android. Nenhum modelo foi adicionado ao APK, nenhum rosto foi processado e `FACE-01` segue aberta; total **10/87**.

## Sonda LiteRT sintética no NX809J — Android 0.10.8 — 2026-12-06

- **Implementação** — Adicionado LiteRT Interpreter standalone `1.4.2`, GPU delegate opcional e os três modelos faciais somente na variante debug. O receiver, protegido pela permissão `DUMP`, roda sob demanda e usa tensores zero; verifica SHA-256 e shapes de entrada e mede cinco execuções por modelo/rota depois de um aquecimento. A rota com `GpuDelegate` pode executar operadores não suportados na CPU, e não será descrita como offload completo. O relatório fica em armazenamento privado do app.
- **Build** — `:app:assembleDebug :app:assembleRelease` passou (`BUILD SUCCESSFUL` em 38 s), incluindo compilação Kotlin, resolução dos AARs e empacotamento. `versionName=0.10.8`, `versionCode=36`. Debug: 35.857.012 bytes, SHA-256 `B553689D203D6E8B14FE63322CCD895E38AD53D294C1232189552E31730434C6`, contém três modelos e runtimes LiteRT. Release unsigned: 21.499.792 bytes, SHA-256 `9E99AE753336BEE2F32EDDFD8D136C281818246C7C7B4202DBC37FD31AE5EA31`; auditoria do ZIP e `dependencyInsight` confirmaram ausência de modelos e LiteRT. Parser PowerShell e `git diff --check` passaram. Uma reconstrução debug posterior à renomeação do backend também passou em 11 s.
- **Execução no NX809J** — APK 0.10.8 instalado sem apagar dados. Com tensores zero e cinco chamadas medidas após aquecimento, CPU (4 threads): detector p50/p95 **2,54/2,78 ms**, landmarks **3,21/3,26 ms**, blendshapes **0,14/0,14 ms**. Inicializações: 3,97/9,79/0,78 ms. O `CompatibilityList` retornou `false`; GPU `unsupported` nos três modelos. O script completou com código 0 após corrigir o parsing CRLF e a entrega do broadcast quando `adbd` roda como root.
- **Limites** — Não houve quadros de câmera/webcam, inferência com pixels, detecção/precisão, FPS ao vivo, processamento EGL, temperatura ou medição de memória. Valores são só cinco inferências de zeros por modelo, não latência por quadro nem throughput da aplicação. Nenhuma webcam, sessão de vídeo ou rede foi usada. Nenhuma tarefa foi marcada; total continua **10/87** e `FACE-01` permanece aberta.
- **Evidência detalhada** — [implementação, execução manual e próximos gates](evidence/offline_face_models_runtime_probe_2026-12-06.md).

## Latência SRT Wi‑Fi com carga sintética — Android 0.10.8 — 2026-12-06

- **Método** — PC e NX809J na mesma LAN; 30 s após o primeiro retorno; 30 ms SRT por perna. Fontes sintéticas a 720p30/1,8 Mb/s, 1080p30/1,8 Mb/s e 1080p30/8 Mb/s. Nenhuma webcam, áudio ou mídia salva.
- **Resultados** — Idade ponta a ponta p50/p95: **309,9/314,9 ms**, **348,7/399,0 ms** e **323,9/348,1 ms**. Na carga 8 Mb/s, o Android recebeu 8,61 Mb/s; RTT SRT p95 entrada/saída **10,99/10,00 ms**, fila p95 **75/1 ms**, sem perdas/retransmissões/descartes. A variação absoluta da idade p95 foi 17,37/26,37/25,73 ms; é métrica do pipeline inteiro, não jitter de rede.
- **Diagnóstico** — A telemetria não indica saturação do Wi‑Fi até 8,61 Mb/s, mas não mede capacidade máxima do enlace. O buffer do player p95 variou de **311 a 473 ms**, candidato para investigar junto com o `ProgressiveMediaSource`; a correlação não prova causalidade. Nenhum ensaio atingiu p95 ≤250 ms.
- **Limite físico** — A tentativa de S600L 1080p30 não abriu captura porque o DirectShow informou que a câmera estava em uso por outro programa. Não encerramos processos; não houve janela física medida. A câmera ficou apenas no PC.
- **Ferramentas** — `measure_synthetic_roundtrip_latency.ps1` ganhou resolução/FPS/bitrate configuráveis e os dois harnesses passaram a aceitar avisos de `adb` no stderr com saída zero. Nenhuma tarefa foi marcada; total **10/87**. [Medições e interpretação](evidence/srt_wifi_synthetic_load_0.10.8_2026-12-06.md).

## Catch-up e perfis SRT em 1080p — Android 0.10.9 — 2026-12-06

- **Instrumentação/build** — `:app:assembleDebug` passou e o APK 0.10.9 (`versionCode=37`) foi instalado por cima do 0.10.8 sem apagar dados. Os diagnósticos debug agora mantêm até 512 KiB e registram a velocidade do player junto do buffer em cada amostra. Nenhuma mudança no algoritmo de reprodução ou no perfil padrão.
- **Método** — Quatro round-trips sintéticos 1920×1080@30, bitrate-alvo 8 Mb/s, 30 s medidos após o primeiro retorno. SRT foi solicitado em 30, 20, 25 e 20 ms por perna. Sem webcam, áudio, captura de tela ou arquivo de mídia.
- **Resultados** — Aos 30 ms: 910 quadros, idade p50/p95 **312,5/331,9 ms**, entrada 0 perdas/descartes. O catch-up passou por 1,10×/1,05× e reduziu o buffer de 580 para 82 ms; depois o player ficou geralmente em 110–140 ms a 1,00×, enquanto a idade permaneceu ~310–313 ms nas janelas estáveis. Aos 20 ms: **296,3/322,3 ms** com um descarte na primeira rodada; repetição **293,2/325,0 ms**, sem perdas/descartes, mas com idade mediana subindo de ~279 para ~320 ms. Aos 25 ms: **295,2/517,3 ms**, quatro perdas/descartes e máximo de 1.709 ms.
- **Conclusão** — As duas execuções de 20 ms não demonstram ganho consistente suficiente para mudar o padrão, e a execução de 25 ms foi instável. Mantido 30 ms por perna como padrão. A fila de reprodução explica parte do arranque, mas não todo o atraso estável; nenhuma configuração atingiu p95 ≤250 ms. A 8–9 Mb/s não apareceu saturação da LAN nestas rodadas; o throughput máximo não foi medido. Não marca tarefa do checklist; total **10/87**. [Dados completos e próximos passos](evidence/srt_player_catchup_latency_0.10.9_2026-12-06.md).

## Sonda de metadados de quadro Media3 — Android 0.10.10 — 2026-12-06

- **Correção de runtime e build** — A primeira execução revelou acesso a uma propriedade de `ExoPlayer` no playback thread (`ERROR_CODE_FAILED_RUNTIME_CHECK`). O diagnóstico passou a ler uma cópia `@Volatile` da velocidade atualizada na thread principal; o APK debug 0.10.10 (`versionCode=38`) foi recompilado e instalado.
- **Associação de quadros** — O PTS de saída é rebaseado pelo encoder e difere do PTS da fonte em cerca de −1,618 s. O harness agora associa o PTS do callback ao PTS FFmpeg da fonte e usa o ID visual do quadro para achar o retorno. A sessão associou 182/231 callbacks; os demais não tinham ID de retorno disponível. Não houve correspondência falsa por usar PTS de streams distintos.
- **Ensaio sintético** — 30 s, 1920×1080/30 FPS, 8.000 kb/s, SRT solicitado/negociado a 30 ms por perna. Idade fonte→PC: 909 IDs, p50/p95 **309,4/433,4 ms**, min/máx 264,9/507,4 ms. Origem→callback Media3: p50/p95 **169,7/282,5 ms**; callback→retorno: **138,0/156,8 ms**. Incerteza de relógio ≤10,40 ms.
- **Excursão e rede** — Na janela 12–16 s, idade p50/p95 **412,3/467,3 ms**; origem→callback **272,9/303,9 ms**, callback→retorno **143,5/165,0 ms**. Entrada SRT RTT p95 9,34 ms/fila 77 ms; saída RTT p95 9,66 ms/fila 1 ms; zero perdas, retransmissões ou descartes. O pico ficou antes do callback, mas essa parcela agrega SRT de entrada, demux, buffer e decodificação.
- **Escopo** — Nenhuma webcam, áudio, captura de tela ou arquivo de mídia foi usado. Nenhuma tarefa marcada; total **10/87**. [Método, evidência e próximo passo](evidence/media3_frame_metadata_probe_0.10.10_2026-12-06.md).

## Buffer do player junto ao callback — Android 0.10.11 — 2026-12-06

- **Build/instalação** — `:app:assembleDebug` passou em 38 s; APK `versionName=0.10.11`, `versionCode=39`, SHA-256 `EED3A489B4E22EF38737A2FF4E553CD06557DC00A9B1ABEB0101BFD76660DA50` instalado no NX809J.
- **Ensaio** — 30 s, 1920×1080/30 FPS, 8.000 kb/s, SRT negociado a 30 ms por perna. 908 IDs fonte→retorno, idade p50/p95 **340,0/409,0 ms**; callbacks Media3 associados **182/230**. Os estágios somam a idade da mesma ID dentro de 0,005 ms; incerteza de relógio ≤9,64 ms.
- **Buffer e pico** — Em 133 callbacks com amostra ≤1,5 s, buffer total p50/p95 **148/253 ms** e `LoadControl` **115/118 ms**. Na janela 12–16 s, idade **367,1/448,7 ms**, origem→callback **233,3/295,1 ms**, callback→retorno **143,8/172,0 ms** e buffer total **161/253 ms**. Coocorrência indica alvo para experimento; a amostragem repetida não prova causa.
- **Rede/limites** — Entrada SRT RTT p95 15,98 ms/fila 107 ms; saída 15,14 ms/fila 1 ms; sem perdas/retransmissões/descartes. Nenhuma webcam, áudio, captura de tela ou gravação de mídia. Checklist permanece **10/87**. [Método, dados agregados e próximo experimento](evidence/player_buffer_callback_correlation_0.10.11_2026-12-06.md).
## Teto de buffer SRT — Android 0.10.12/0.10.13 — 2026-12-06

- **Método** — Ensaios sintéticos sequenciais 1080p30/8 Mb/s/SRT 30 ms por perna, 30 s cada. 0.10.12 usou 80 ms; 0.10.13 restaurou 120 ms.
- **Resultado** — 80 ms: idade p50/p95 **541,9/817,2 ms**, buffer total **219/629 ms**, fila de entrada p95 **339 ms**, 53 pares `BUFFERING→READY`. 120 ms: **334,3/449,9 ms**, buffer **142/222 ms**, fila **68 ms**, 14 pares. Nenhuma perda SRT.
- **Decisão** — Rejeitado 80 ms e mantido 120 ms. A rede variou entre ensaios, então o resultado não isola toda a causa; buffers/fila/latência co-variaram. Sem webcam ou mídia gravada; checklist **10/87**. [Detalhes e ressalvas](evidence/loadcontrol_buffer_80ms_ab_0.10.12_0.10.13_2026-12-06.md).

## Enumeração atual da webcam física — Windows — 2026-12-06

- **Resultado** — `pc_agent.ps1 -Mode devices` e FFmpeg/DirectShow listaram somente `EMEET STUDIO Virtual Camera` e `OBS Virtual Camera`; Plug and Play mostrou apenas o endpoint EMEET virtual e não o VID `328F` / PID `00EF` da S600L física.
- **Limite** — Nenhuma captura foi aberta e nenhuma mídia foi criada. O round-trip físico histórico permanece válido; não foi repetido porque o dispositivo físico não aparece na enumeração atual. Nenhuma tarefa marcada; total **10/87**. [Verificações e próximo passo](evidence/s600l_not_enumerated_2026-12-06.md).

## Round-trip físico S600L — Android 0.10.13 — 2026-12-06

- **Método** — S600L USB somente no PC, 1280×720/30, rotação 0°, SRT 30 ms por perna; o PC usou receptor FFmpeg. Marcadores de latência foram analisados em memória; não houve gravação de vídeo/áudio.
- **Resultado** — 951 quadros H.264 retornaram em 31,15 s (~30,5 FPS), com 950 IDs pareados. Entrada Android 720p, encoder e saída ativos; 0 perdas, retransmissões ou descartes nas amostras SRT. Idade pós-DirectShow p50/p95 **356,0/788,6 ms**; janela estável 8–24 s **351,7/500,5 ms**. O alvo p95 ≤250 ms não passou.
- **Limite** — Esta medição de latência usou receptor FFmpeg e não passou pelo OBS. A tentativa OBS separada inicialmente expirou no RPC `CreateScene`; o harness foi corrigido para selecionar o canvas do programa e enviar seu `canvasUuid`. A integração física OBS passou em execução posterior; veja a evidência separada. O p95 de latência desta medição permanece acima da meta. Nenhuma caixa marcada; total **10/87**. [Métricas e limites](evidence/s600l_android_0.10.13_physical_roundtrip_2026-12-06.md).

## Round-trip físico S600L até OBS — Android 0.10.13 — 2026-12-06

- **Correção do harness** — OBS 33.0.3 com obs-websocket 5.7.6 expôs a API de canvases. O harness agora identifica o canvas que contém a cena atual e fornece `canvasUuid` ao criar a cena/entrada e ao remover a cena temporária. A primeira tentativa havia expirado em `CreateScene` por omitir esse contexto.
- **Validação do OBS** — O modo OBS-only executou `CreateScene`, `CreateInput`, troca/restauração da cena de programa, quatro consultas de screenshot e remoção dos recursos; 4/4 amostras eram distintas em 1280×720. Nenhum arquivo de imagem foi salvo.
- **Ensaio físico integrado** — S600L conectada por USB somente ao PC; NX809J Android 16/API 36 com app debug 0.10.13 (`versionCode=41`); 1280×720/30, rotação 0°, SRT configurado em 30 ms por perna; OBS 33.0.3/obs-websocket 5.7.6; duração 18 s.
- **Resultado** — OBS reportou `OBS_MEDIA_STATE_PLAYING`; seis amostras internas do retorno tinham hashes distintos e resolução 1280×720; FPS ativo ~30. O app reportou entrada 1280×720, submissões ao encoder e à prévia, saída aberta/em streaming e modo de origem negociado. O teste terminou com limpeza da cena/entrada temporárias e sem processo OBS residual.
- **Privacidade e limites** — Sem gravação de vídeo/áudio, sem salvar screenshots e sem enviar mídia. O harness mantém amostras e hashes em memória. Este ensaio confirma presença de quadros novos no OBS, mas não mede latência fonte→OBS, sincronismo A/V, recuperação ou estabilidade prolongada. Uma sessão separada testou parada/reinício da captura física; não equivale a queda de Wi‑Fi. A latência física medida separadamente com FFmpeg continua acima do alvo p95 ≤250 ms; esse resultado não é atribuído ao ensaio OBS. Nenhuma caixa marcada; total **10/87**. [Evidência detalhada](evidence/s600l_android_0.10.13_obs_roundtrip_2026-12-06.md).

## Recuperação física após reinício da captura — Android 0.10.13 — 2026-12-06

- **Método** — S600L USB somente no PC; NX809J Android 16/API 36 com app debug 0.10.13 (`versionCode=41`); OBS 33.0.3/obs-websocket 5.7.6; 1280×720/30, rotação 0°, SRT configurado em 30 ms por perna. Sessão prevista para 48 s; o harness encerrou o processo de captura no PC por 5 s e iniciou uma nova captura.
- **Resultado** — O processo parou no segundo 19,1 e foi reiniciado no segundo 26,7. O Android registrou falha de transporte após a reprodução parar e depois retomou o player. OBS reportou `PLAYING`, ~30 FPS e 8/8 amostras de 1280×720 com hashes distintos; após o reinício, 5/5 amostras eram novas. A entrada Android, encoder, prévia e saída permaneceram confirmados.
- **Limites/privacidade** — Isso comprova recuperação após parada/reinício da fonte no PC, não após desligar o Wi‑Fi, trocar de rede ou perder pacotes. Não mede latência ponta a ponta, sincronismo A/V ou estabilidade de 30 minutos. Sem gravação de áudio/vídeo; screenshots e hashes foram processados em memória e nenhuma imagem foi salva. Checklist permanece **10/87**. [Procedimento e evidência](evidence/s600l_android_0.10.13_obs_recovery_2026-12-06.md).

## Idade de quadro física no OBS — 2026-12-06

- **Correção temporal** — O logger PowerShell recebia as linhas `showinfo` depois do PTS do quadro. A sonda agora calcula o timestamp de origem com o `start` DirectShow + `pts_time`, mapeado para QPC, e mede em separado a latência de observação do logger. O atraso de leitura ficou p50/p95 em **114/173 ms**; o timestamp atrasado não é usado para calcular idade.
- **Ensaio de referência** — S600L ligada por USB somente ao PC; NX809J/app 0.10.13 (`versionCode=41`); OBS 33.0.3/obs-websocket 5.7.6; 1280×720/30; SRT 30 ms por perna. O fluxo ficou em `PLAYING`, ~30 FPS, com entrada Android, encoder, prévia e saída ativos. Foram pareados **115 IDs distintos**.
- **Latência** — Idade no início do pedido de screenshot p50/p95 **943,2/1.020,0 ms**; no recebimento **1.042,2/1.119,5 ms**. O RPC WebSocket levou p50/p95 **97,0/130,6 ms**. Na telemetria Android, buffer do player p50/p95 **114/133 ms**; RTT SRT de entrada/saída p95 **5,19/5,10 ms**, buffer SRT **11/1 ms**, sem perdas/retransmissões/descartes.
- **Experimentos OBS** — `ffmpeg_options=fflags=nobuffer` não reduziu a idade (request-start p95 **1.046,7 ms**). `hw_decode=true` foi confirmado no log do OBS em AMD Radeon Graphics e também não reduziu a idade (p95 **1.049,8 ms**). Ambas as opções ficaram temporárias; o perfil padrão segue sem elas.
- **Ferramenta/privacidade** — AST PowerShell, `git diff --check` e decodificação em memória do marcador PNG 640×360 (`42330`) passaram. Uma tentativa de percentis só sintéticos foi excluída porque não havia âncora PTS/QPC validada; o medidor continua físico. Screenshots, vídeo e áudio não foram gravados; somente CSV/logs locais ficaram em `%TEMP%`. A medição não inclui exposição do sensor nem identifica ainda qual etapa acrescenta o atraso maior. Meta p95 ≤250 ms segue aberta, nenhuma caixa marcada, total **10/87**. [Método, métricas e próximo passo](evidence/obs_marker_age_instrumentation_2026-12-06.md).

## Build limpo debug 0.10.13 — 2026-12-06

- `.\gradlew.bat clean assembleDebug` concluiu com `BUILD SUCCESSFUL`; 37 tarefas foram executadas após limpeza, incluindo compilação Kotlin e empacotamento. Gradle 9.4.1.
- APK local: `app/build/outputs/apk/debug/app-debug.apk`, versão `0.10.13` (`versionCode=41`), 35.829.818 bytes, SHA-256 `1E59C9E0882A02099975C9E02186C1680477223B9EAD2B17EFA3BB87F344B1A8`.
- O compilador emitiu avisos de depreciação para `statusBarColor` e `navigationBarColor` em `MainActivity.kt`; não houve erro de compilação.
- **Escopo** — Esta evidência comprova compilação e geração do APK debug. O NX809J não estava listado no ADB; não houve instalação, execução no telefone nem validação de câmera/stream/OBS. O APK é artefato local ignorado pelo Git. O checklist permanece **10/87**. Detalhes: [relatório do build](evidence/android_clean_build_0.10.13_2026-12-06.md).
