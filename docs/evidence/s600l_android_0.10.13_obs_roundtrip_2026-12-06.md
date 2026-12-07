# Round-trip físico S600L até OBS — Android 0.10.13 — 2026-12-06

## Configuração

- EMEET SmartCam S600L conectada por USB somente ao PC; ID DirectShow `cam-51918c6ee6c5`.
- REDMAGIC 11 Pro / NX809J, Android 16/API 36, app debug 0.10.13 (`versionCode=41`), desbloqueado durante o ensaio.
- OBS Studio 33.0.3, obs-websocket 5.7.6.
- Captura 1280×720 a 30 FPS, rotação 0°, SRT configurado em 30 ms por perna, duração 18 s.
- Fluxo: S600L → captura no PC → Android para processamento → retorno ao PC → fonte temporária do OBS.

## Resultado observado

- OBS informou `OBS_MEDIA_STATE_PLAYING`.
- Foram consultadas seis amostras do retorno pelo `GetSourceScreenshot`; as seis tinham hashes distintos e resolução 1280×720. Pixels e imagens permaneceram em memória e não foram gravados.
- FPS ativo observado no OBS: aproximadamente 30,0.
- O app informou entrada Android em 1280×720, submissões ao encoder e à prévia, saída aberta/em streaming e negociação da origem em 1280×720 a 30 FPS.
- A execução concluiu a limpeza: cena e entrada temporárias removidas e cena de programa original restaurada.

## Correção do timeout no OBS

O ensaio inicial autenticava no WebSocket, mas expirava em `CreateScene`. O OBS instalado oferece a API de canvas do obs-websocket 5.7.6. O harness passou a consultar `GetCanvasList`, localizar o canvas que contém a cena de programa corrente e informar `canvasUuid` nas operações de cena/entrada pertinentes. Uma validação OBS-only posterior confirmou criação, troca, quatro amostras distintas 1280×720, restauração e remoção dos objetos temporários.

O modo opcional `-TraceObsProtocol` registra tipos/IDs de requisição e resumos de versão/contagem, em vez de despejar respostas do OBS que podem conter nomes de cenas/fontes. As amostras de screenshot não são incluídas nos logs.

## Limites

Esta sessão confirma o caminho físico PC → NX809J → fonte OBS em 720p30, mas não mediu idade do quadro ponta a ponta, sincronismo A/V, estabilidade prolongada nem recuperação após queda de Wi‑Fi. Um ensaio separado interrompeu e reiniciou a captura no PC e confirmou a retomada; não representa falha real da rede. Não houve gravação de mídia nem captura de áudio. Uma medição física separada com o receptor FFmpeg registrou p50/p95 de 356,0/788,6 ms (janela 8–24 s: 351,7/500,5 ms), portanto a meta p95 ≤250 ms continua pendente; os números FFmpeg não foram medidos pelo ensaio OBS.

O diagnóstico SRT ficou local em `%TEMP%\snapdragon-obs-roundtrip-c1bfb120f17347628cbbe66072c0d7b8`; não contém vídeo ou áudio. Nenhum arquivo de imagem foi salvo.
