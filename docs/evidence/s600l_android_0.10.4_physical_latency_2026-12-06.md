# Round-trip físico S600L no Android 0.10.4

Data: 2026-12-06
Dispositivo: REDMAGIC 11 Pro / NX809J, Android 16 / API 36
APK: Android 0.10.4 (`versionCode=32`), debug
Webcam: EMEET S600L conectada por USB somente ao PC

## Procedimento

- O NX809J estava desbloqueado e autorizado por ADB. O harness `tools/measure_physical_camera_roundtrip.ps1` iniciou o app debug e uma captura DirectShow da S600L no PC.
- Captura solicitada: MJPEG 1280×720 a 30 FPS; encoder PC `auto`; rotação PC 0°.
- O PC publicou a entrada SRT para o telefone; o app recebeu/decodificou, passou o vídeo pela ponte EGL e publicou retorno SRT ao receptor no PC.
- Latência configurada: 30 ms por perna. A idade é pareada por IDs do padrão diagnóstico e começa após a entrega do quadro pelo DirectShow. Não inclui exposição do sensor nem o tempo interno de captura da câmera.
- O receptor descartou os quadros depois de ler o recorte do contador em memória. Não foram gravados quadros completos, vídeo, áudio nem tela.

## Resultado ponta a ponta

- Primeiro quadro retornado: **7,9 s** após iniciar o app.
- Receptor: **914 quadros em 30,53 s**, aproximadamente **29,90 FPS**; **913 IDs únicos** pareados origem→retorno.
- Idade pós-DirectShow: n=913, mínimo **265,7 ms**, p50 **295,6 ms**, p95 **445,3 ms**, máximo **466,3 ms**.
- Meta p95 ≤250 ms: **não passou**.
- Variação absoluta entre idades de quadros consecutivos: p50/p95 **1,86/18,67 ms**; EWMA final **9,62 ms**. Essa variação inclui todo o pipeline PC→SRT→Android→SRT→PC e não é jitter exclusivo da rede.

## Evolução ao longo da janela

| Janela após o primeiro quadro retornado | Amostras | Idade p50 | Idade p95 |
| --- | ---: | ---: | ---: |
| 0–4 s | 120 | 305,9 ms | 321,4 ms |
| 4–8 s | 120 | 293,0 ms | 308,0 ms |
| 8–12 s | 119 | 292,3 ms | 307,1 ms |
| 12–16 s | 120 | 294,4 ms | 310,3 ms |
| 16–20 s | 120 | 293,3 ms | 310,6 ms |
| 20–24 s | 115 | 291,7 ms | 425,8 ms |
| 24–28 s | 121 | 439,5 ms | 449,7 ms |
| 28–32 s | 78 | 338,8 ms | 398,3 ms |

A janela 8–24 s ficou em p50/p95 **292,9/312,0 ms**. A elevação mais clara ocorreu depois de aproximadamente 20 s; na janela final a idade caiu parcialmente.

## Transporte e buffer do player

| Métrica | Entrada SRT p50/p95 | Saída SRT p50/p95 |
| --- | ---: | ---: |
| RTT | 4,73/5,16 ms | 4,68/5,04 ms |
| Fila do socket | 8/13 ms | 1/2 ms |
| Incrementos de perda/retransmissão/descarte | 0/0/0 | 0/0/0 |

O buffer reportado pelo player Android ficou em p50/p95 **121/263 ms**; o buffer de `LoadControl` ficou em **114/119 ms**. Amostras do player chegaram a **236–252 ms** perto da janela de maior idade. Nos dados de SRT, RTT e filas permaneceram baixos e não houve perdas correspondentes ao aumento da idade.

Essa relação temporal é aproximada: a idade é agrupada por janelas do receptor, o player é amostrado em intervalos próprios e as métricas SRT chegam por direção. O aumento do buffer perto do atraso sugere investigar acumulação no player/decodificador, mas não prova que esse seja o único mecanismo. A medição não isola exposição/captura da webcam, fila DirectShow, decoder, EGL, encoder ou agendamento do Android.

## Integridade e estado do sistema

- O app recebeu 1280×720; a saída do telefone ficou ativa e o receptor recebeu H.264 nessa resolução.
- Houve zero tentativas iniciais de reconexão e zero diagnósticos fatais do player, encoder/saída ou FFmpeg.
- A webcam ficou no PC durante toda a medição. Não se conectou nada à USB do NX809J.
- O contador visual foi recortado e lido em memória pelo harness; nenhuma imagem completa foi persistida. Logs e CSVs permaneceram em `%TEMP%`.
- A configuração `stay_on_while_plugged_in` voltou ao valor original `0` ao encerrar.

## Próximo diagnóstico

Adicionar uma correlação por relógio monotônico comum para chegada do player, posição/buffer, callback do decoder, submissão EGL, timestamp do encoder e envio/retorno SRT. Repetir a sessão somente depois de instrumentar essas fronteiras; não reduzir buffers ou atribuir o aumento ao Wi‑Fi com base nesta amostra. A meta p95 ≤250 ms continua aberta e nenhuma tarefa do plano foi marcada.
