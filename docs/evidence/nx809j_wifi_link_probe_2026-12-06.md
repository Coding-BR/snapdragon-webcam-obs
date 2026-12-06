# Leitura de estado Wi‑Fi do NX809J — 2026-12-06

## Método

Consulta somente leitura via ADB a `dumpsys wifi`/`dumpsys connectivity`. Nenhum pacote de mídia foi enviado, nenhum ajuste de rede foi feito e nenhum app foi aberto. O NX809J estava bloqueado.

## Observação

- Frequência associada: **5745 MHz**, banda de **5 GHz**, padrão reportado **802.11ac**.
- Taxas de enlace reportadas no instante da consulta: TX **866 Mb/s**, RX **585 Mb/s**; RSSI reportado **−25 dBm**.
- SSID, BSSID, endereço IP e MAC foram omitidos.

Essas taxas são do enlace Wi‑Fi informado pelo Android, não throughput medido da aplicação, nem taxa SRT. Não houve conexão de vídeo ativa; portanto esta leitura não mede jitter, perda, capacidade máxima ou latência.

## Uso na próxima comparação

A evidência física anterior foi coletada em 2,4 GHz/canal 11, com p50/p95 de idade de quadro 297,3/328,0 ms. Quando o telefone estiver desbloqueado, repetir o mesmo ensaio da S600L — webcam USB somente no PC — nas condições atuais de 5 GHz. Comparar taxa SRT, RTT/perdas, variação interquadros e idade p50/p95; não atribuir diferença à banda sem repetir com fonte e receptor iguais.
