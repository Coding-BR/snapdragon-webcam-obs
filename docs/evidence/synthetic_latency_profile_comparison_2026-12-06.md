# Comparação sintética de latência — 2026-12-06

## Escopo e método

O teste envia um padrão de vídeo gerado no PC por SRT ao NX809J e recebe o retorno no mesmo PC. Um marcador binário de 16 bits identifica os quadros; o mesmo relógio monotônico do PC marca a origem e a leitura do retorno. O cálculo inclui as duas pernas SRT e o processamento Android (decodificação, EGL e codificação). Não mede exposição da webcam, renderização do OBS nem o painel/display.

O ensaio não abriu webcam nem microfone, não capturou a tela do telefone e não gravou mídia. FFmpeg descartou o retorno depois de ler os marcadores. Os logs e amostras numéricas permaneceram em `%TEMP%`.

## Comparação inicial (supersedida)

Build instalado durante esta comparação: Android 0.9.6 (`versionCode=24`). Cada execução durou 24 s; um leitor em background começou antes da origem para registrar continuamente a chegada dos quadros ao PC. Os valores agregam as amostras de 4–20 s:

| SRT por perna | p50 estável | p95 estável | p50 nas janelas 4–8 / 8–12 / 12–16 / 16–20 s |
| ---: | ---: | ---: | --- |
| 60 ms | 915,2 ms | 931,7 ms | 911 / 917 / 918 / 920 ms |
| 40 ms | 876,9 ms | 889,9 ms | 868 / 878 / 881 / 882 ms |
| 30 ms | **805,3 ms** | **851,8 ms** | 793 / 792 / 838 / 841 ms |
| 20 ms | 863,5 ms | 894,3 ms | 857 / 854 / 879 / 882 ms |

No perfil de 30 ms, 423 amostras entre 4 e 20 s deram p50 **805,3 ms** e p95 **851,8 ms**. O teste associou 696 IDs de quadro únicos; o PC emitiu 720 eventos de origem. No intervalo inicial de 0–4 s, a idade foi p50 1.435 ms/p95 4.644 ms; há uma rajada de quadros antigos durante a inicialização, e o atraso de partida ainda precisa ser reduzido.

## Diagnósticos do telefone

No ensaio de 30 ms, `totalBufferedDuration` do player Android foi p50 133 ms / p95 414 ms; o valor observado pelo LoadControl foi p50 112 ms / p95 118 ms. A compensação dinâmica mudou a velocidade para 1,10× e depois 1,00× conforme o buffer caiu. A saída SRT ficou aberta e em streaming. Não houve `player_error`, falha fatal de saída ou esgotamento de reconexões em nenhum dos quatro perfis.

O decoder selecionado foi `c2.qti.avc.decoder`, acelerado por hardware. Ele não anuncia suporte a `FEATURE_LowLatency`; por isso o app não forçou `KEY_LOW_LATENCY`. O buffer máximo do LoadControl foi reduzido a 120 ms, e a compensação não excede 1,10×.

## Decisão e limites da comparação inicial (supersedida)

Os resultados de 20/30/40/60 ms desta seção não devem orientar o perfil: o FFmpeg receptor ainda usava buffering padrão. A medição corrigida, repetida abaixo no 0.9.7, mantém 30 ms provisoriamente por ter ficado melhor que 20 ms; o p95 de 330 ms ainda excede a meta MVP de 250 ms.

O APK medido é 0.9.6 (`versionCode=24`, SHA-256 `8AFFA39BCB803193B68CF948E1FBF8328C5483165D54EA17CF5F99BDA3A15B0D`), compilado, instalado e exercitado no NX809J/API 36. A medição não é da webcam física: a S600L foi validada separadamente no caminho PC → NX809J → FFmpeg e OBS.

Nenhuma tarefa do plano foi marcada. Logs brutos ficaram em `%TEMP%` e não foram adicionados ao repositório.

## Recalibração do receptor local — 2026-12-06

A primeira versão do medidor deixava o FFmpeg receptor do retorno usar o buffering padrão. A estimativa anterior de aproximadamente 805 ms e a comparação entre perfis de 20/30/40/60 ms não são comparáveis ao atraso do pipeline sem corrigir esse receptor; não usar aquela tabela para escolher o perfil. O medidor agora passa `-fflags +nobuffer -flags low_delay` antes da entrada SRT e usa argumentos compatíveis com Windows PowerShell 5.1.

Uma execução corrigida, com SRT a 30 ms por perna, durou 24 s e pareou 531 IDs consecutivos (185–715) entre a origem e o retorno. O retorno começou depois da fonte sintética e sustentou aproximadamente 30 FPS. Idade dos quadros: p50 **311,6 ms** / p95 **468,0 ms** incluindo o começo; nos 404 samples entre 4 e 20 s, p50 **307,5 ms** / p95 **330,1 ms**. O p50 por janela de 4 s foi 284,0 / 295,8 / 313,4 / 313,1 ms. Essa é uma estimativa PC-origem→PC-retorno que inclui as duas pernas SRT e o processamento Android; não inclui exposição da webcam, OBS ou painel/display.

Diagnósticos dessa execução: `totalBufferedDuration` Android p50 121 ms / p95 528 ms; buffer observado pelo LoadControl p50 113 ms / p95 116 ms. O decoder permaneceu `c2.qti.avc.decoder` por hardware e não declara `FEATURE_LowLatency`. A execução usou um APK experimental 0.9.6 que solicitava `MediaFormat.KEY_LATENCY=0` ao encoder (SHA-256 `EF9A9748C538FE995B1E4BA0F9E740086BAB13F37BC7B55C55C89B2453D2314`); os logs confirmam a solicitação, mas não confirmam que o codec a aplicou. A comparação subsequente está abaixo: o 0.9.7 sem a dica não mostrou ganho consistente perdido por removê-la, portanto a opção continua fora do código.

O ensaio sintético não usou webcam, microfone, captura de tela ou gravação de mídia. O CSV e os logs ficaram em `%TEMP%` e não foram adicionados ao repositório. Nenhuma tarefa do plano foi marcada.

## Perfil 30 ms repetido e comparação sem dica do encoder — 2026-12-06

Com o APK 0.9.7 (`versionCode=25`) sem `MediaFormat.KEY_LATENCY`, duas execuções de 24 s a 30 ms por perna produziram 817 amostras entre 4–20 s: p50 agregado **300,7 ms**, p95 **330,1 ms**. Os resultados individuais foram p50/p95 **298,8/366,8 ms** e **302,7/316,2 ms**. As duas retornaram 532 IDs únicos e contínuos, aproximadamente 30 FPS.

Uma execução com a dica experimental `KEY_LATENCY=0` (APK 0.9.6 experimental, hash já registrado acima) produziu p50/p95 **307,5/330,1 ms**; portanto, não mostrou ganho de p50 nem p95 contra o agregado de referência. A dica não está no código atual e não será adotada com essa evidência.

Com o APK 0.9.7, uma execução a 20 ms por perna deu 383 amostras estáveis, p50 **375,9 ms** e p95 **394,8 ms**; retornou 506 IDs únicos, contra 532 a 30 ms. Buffer do player Android: p50 205 ms/p95 353 ms; LoadControl p50 112 ms/p95 116 ms. No aparelho e rede atuais, 20 ms piorou o atraso e reduziu quadros retornados. 30 ms permanece o perfil provisório.

Os ensaios não usaram webcam, áudio, captura da tela do telefone ou gravação. Os CSVs e logs ficaram em `%TEMP%`. Nenhuma tarefa foi marcada.

## Perfil 25 ms repetido — 2026-12-06

Com o APK 0.9.7, duas execuções de 24 s a 25 ms por perna produziram 407 amostras estáveis cada, no intervalo 4–20 s. A primeira deu p50/p95 **292,1/301,1 ms**; a segunda, **304,1/333,3 ms**. As 814 amostras combinadas deram **296,1/329,6 ms**, praticamente iguais às 817 amostras de referência a 30 ms (**300,7/330,1 ms**). O pequeno ganho agregado a 25 ms não se repetiu em ambas as execuções, então não justifica trocar o padrão de 30 ms. 20 ms continua claramente pior neste aparelho/rede.

O início continuou variável: nos primeiros 4 s, p95 foi 391,8 e 391,6 ms; depois, as janelas estáveis ficaram entre p95 294,7 e 336,6 ms. Em snapshots do app, o p95 da atualização da textura ficou abaixo de 0,8 ms; a submissão EGL ao encoder e à prévia ficou perto de 1,1 ms. Esses trechos do compositor não explicam os ~300 ms ponta a ponta. `totalBufferedDuration` do player foi p50/p95 128/372 ms e 120/374 ms; o LoadControl ficou 111/117 ms e 110/117 ms. O teste experimental de buffer mais baixo está registrado abaixo.

O teste foi sintético PC → NX809J → PC, com marcador de quadro e relógio monotônico do PC; não mediu exposição da S600L, renderização do OBS nem display. Não usou webcam, áudio, captura da tela do telefone ou gravação de mídia. Logs e CSVs permaneceram em `%TEMP%`. Nenhuma tarefa foi marcada; a meta MVP p95 ≤250 ms continua aberta.

## Experimento de buffer Android reduzido — 2026-12-06

O APK experimental 0.9.8 (`versionCode=26`, SHA-256 `63146830650E17102CFC73BAF9E5F26DCB87FD594FF74744E567A9688B7EA38D`) reduziu o teto do LoadControl de 120 para 60 ms, o buffer inicial de 50 para 20 ms e o de retomada de 100 para 40 ms. Uma medição sintética de 24 s a 30 ms por perna ficou instável: 328 amostras entre 4–20 s tiveram p50 **485,4 ms** e p95 **693,4 ms**; houve uma janela 4–8 s com apenas 7 amostras, e o Android registrou `ERROR_CODE_FAILED_RUNTIME_CHECK` seguido de reconexão. O medidor coletou 382 quadros de retorno, mas somente 326 IDs únicos pareados. `totalBufferedDuration` foi p50/p95 163/519 ms; LoadControl 56/61 ms.

A alteração reduziu o buffer observado pelo LoadControl, mas aumentou o atraso real e provocou falha/reconexão. A variante foi descartada; o código e o NX809J foram restaurados ao 0.9.7 (`versionCode=25`, SHA-256 `AB781980B80C385A7D0FF72467633A51333C4CF0499563907AE9D6C925EF759E`), com o limite de 120/50/100 ms. Não usar 0.9.8 como build de referência.

Uma segunda variante 0.9.8 isolou o teto de 100 ms e manteve os buffers de início/retomada em 50/100 ms. O APK (`versionCode=26`, SHA-256 `C9D85929D5BA71FB851A648D9D67DE0D9C1BDB2FFCAC0967D313B21ADE415874`) não teve erro de reprodução e retornou 531 IDs únicos, mas a medição completa ficou em p50/p95 **314,1/358,8 ms**; no recorte estável, 407 amostras deram **314,4/329,7 ms**. `totalBufferedDuration` foi p50/p95 136/339 ms e LoadControl 95/97 ms. Frente ao 0.9.7 a 120 ms (300,7/330,1 ms estáveis), o p95 não melhorou de modo relevante e o p50 piorou. A variante também foi descartada; o aparelho foi restaurado ao 0.9.7.

## Diagnóstico da linha de tempo progressiva

No diagnóstico do app durante SRT, o player registra `isCurrentMediaItemLive=true`, `isCurrentMediaItemDynamic=false` e `currentLiveOffset=TIME_UNSET`. Isso coincide com a implementação do `ProgressiveMediaSource`, que publica a janela com `isDynamic=false`. A documentação do Media3 diz que um stream progressivo ao vivo não tem live window e só pode tocar em uma posição; a configuração automática de offset/catch-up descrita pelo Media3 é para streams adaptativos. Portanto, a lógica atual de aceleração baseada apenas em `totalBufferedDuration` não tem uma medida do live edge para corrigir o atraso. É um limite do caminho atual, não prova de que seja a única fonte dos ~300 ms. Fontes primárias: [guia Media3 de live streaming](https://developer.android.com/media/media3/exoplayer/live-streaming) e [`ProgressiveMediaSource`](https://github.com/androidx/media/blob/release/libraries/exoplayer/src/main/java/androidx/media3/exoplayer/source/ProgressiveMediaSource.java).

A negociação SRT também usa o maior valor entre a latência de recepção e a latência mínima pedida pelo peer; a documentação recomenda cautela ao configurar menos que o padrão de 120 ms fora de redes dedicadas. As execuções locais configuraram 25/30 ms nos dois lados, mas o medidor não leu de volta o valor negociado de cada socket. Fonte primária: [opções de socket SRT](https://github.com/Haivision/srt/blob/master/docs/API/API-socket-options.md) e [modelo de latência SRT](https://github.com/Haivision/srt/blob/master/docs/features/latency.md).

Próximo passo de M1: concluir `SPIKE-02`, comparar uma recepção WebRTC/stream com janela dinâmica ou uma ingestão que possa descartar com segurança quadros antigos, usando o mesmo relógio e a mesma fonte sintética. Manter o SRT em 30 ms como referência até demonstrar menor latência sem rebuffer/reconexão. A meta MVP p95 ≤250 ms permanece aberta.

## Terceira variante de catch-up — 2026-12-06

Uma variante 0.9.8 manteve o teto de LoadControl em 120 ms e alterou somente o catch-up: 1,05× a partir de 150 ms, 1,10× acima de 300 ms e retorno a 1,0× até 100 ms. O teste retornou 531 IDs únicos a aproximadamente 30 FPS, sem erro do player. No recorte estável, 400 amostras deram p50/p95 **311,9/338,8 ms**; o ensaio completo ficou em **317,4/446,5 ms** e o início 0–4 s teve p95 509,6 ms. O buffer inicial chegou a 709 ms, acionou 1,10× e caiu para 91 ms, quando voltou a 1,0×. `read_failed` ocorreu depois que o teste encerrou o emissor.

Contra a referência 0.9.7 a 30 ms (p50/p95 estáveis 300,7/330,1 ms), o catch-up antecipado piorou p50 em 11,2 ms e p95 em 8,7 ms. A variante foi descartada; o código e NX809J foram restaurados ao 0.9.7 (SHA-256 `AB781980B80C385A7D0FF72467633A51333C4CF0499563907AE9D6C925EF759E`). Não continuar ajustando limiares sem uma medida real de live edge ou estatísticas de decodificação.
