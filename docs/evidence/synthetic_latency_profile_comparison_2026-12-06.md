# Comparação sintética de latência — 2026-12-06

## Escopo e método

O teste envia um padrão de vídeo gerado no PC por SRT ao NX809J e recebe o retorno no mesmo PC. Um marcador binário de 16 bits identifica os quadros; o mesmo relógio monotônico do PC marca a origem e a leitura do retorno. O cálculo inclui as duas pernas SRT e o processamento Android (decodificação, EGL e codificação). Não mede exposição da webcam, renderização do OBS nem o painel/display.

O ensaio não abriu webcam nem microfone, não capturou a tela do telefone e não gravou mídia. FFmpeg descartou o retorno depois de ler os marcadores. Os logs e amostras numéricas permaneceram em `%TEMP%`.

## Comparação de janelas de 4 segundos

Build instalado durante esta comparação: Android 0.9.5 (`versionCode=23`). Cada execução durou 24 s; os valores abaixo são p50 da idade dos quadros pareados, já dentro da janela estável de 4–20 s:

| SRT por perna | 4–8 s | 8–12 s | 12–16 s | 16–20 s | Resultado |
| ---: | ---: | ---: | ---: | ---: | --- |
| 60 ms | 931 ms | 945 ms | 945 ms | 945 ms | Estável |
| 40 ms | 877 ms | 908 ms | 909 ms | 901 ms | Estável |
| 30 ms | 867 ms | 873 ms | 872 ms | 874 ms | Estável; menor atraso sem deriva observada |
| 20 ms | 798 ms | 790 ms | 909 ms | 1.149 ms | Deriva acentuada; rejeitado |

No perfil de 30 ms, 426 amostras entre 4 e 20 s deram p50 **872,1 ms** e p95 **886,7 ms**. O teste associou 695 IDs de quadro únicos; o PC emitiu 720 eventos de origem. O início da sessão ficou muito mais atrasado: p50 1.458 ms e p95 5.363 ms na janela 0–4 s, por isso a estabilização ainda precisa de atenção.

## Diagnósticos do telefone

No ensaio de 30 ms, `totalBufferedDuration` do player Android foi p50 132 ms / p95 298 ms; o valor observado pelo LoadControl foi p50 115 ms / p95 118 ms. A compensação dinâmica mudou a velocidade para 1,10×, 1,05× e depois 1,00× conforme o buffer caiu. A saída SRT ficou aberta e em streaming. Não houve `player_error`, falha fatal de saída ou esgotamento de reconexões.

O decoder selecionado foi `c2.qti.avc.decoder`, acelerado por hardware. Ele não anuncia suporte a `FEATURE_LowLatency`; por isso o app não forçou `KEY_LOW_LATENCY`. O buffer máximo do LoadControl foi reduzido a 120 ms, e a compensação não excede 1,10×.

## Decisão e limites

30 ms por perna passa a ser o padrão do app e dos scripts. 20 ms aparentou menor atraso no começo, mas acumulou cerca de 350 ms adicionais até o fim; 60 ms permaneceu estável, porém aproximadamente 72 ms mais lento no p50 estável. O atraso sintético estável de cerca de 0,87 s continua alto e não deve ser descrito como baixa latência adequada para uso final.

O APK 0.9.6 (`versionCode=24`, SHA-256 `8AFFA39BCB803193B68CF948E1FBF8328C5483165D54EA17CF5F99BDA3A15B0D`) foi compilado e instalado. A tentativa de repetir a sonda com essa versão parou antes de iniciar porque o telefone estava bloqueado; os resultados numéricos acima pertencem ao 0.9.5 com endpoints explicitamente configurados a 30 ms. A repetição com o 0.9.6 e o ensaio físico da EMEET S600L PC → NX809J → PC aguardam o telefone desbloqueado.

Nenhuma tarefa do plano foi marcada. Logs brutos ficaram em `%TEMP%` e não foram adicionados ao repositório.
