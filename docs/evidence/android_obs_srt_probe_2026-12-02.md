# Fluxo sintético sustentado Android → OBS — 2026-12-02

## Ambiente e fluxo

- Telefone: REDMAGIC 11 Pro / NX809J, Android 16 (API 36), Snapdragon Webcam Lab debug 0.8.3 (`versionCode=11`).
- PC: Windows, OBS Studio 33.0.3 e FFmpeg 9.1.
- Fonte: `testsrc2` gerada no PC, H.264/AAC, 1280×720, 30 FPS, 18 s (540 quadros); não foi usada câmera.
- Ida: FFmpeg PC → SRT caller → app Android listener na porta 38827.
- Volta: app Android → SRT caller → Media Source temporária do OBS em modo listener na porta 38828.
- A cena e a fonte OBS permaneceram ativas até o emissor sintético terminar. O OBS gravou temporariamente a saída para validação técnica.

## Evidência observada

- A API do OBS reportou `videoActive=true` e `videoShowing=true` nas consultas feitas durante o fluxo; esses campos indicam estado/visibilidade da fonte, não substituem a leitura da gravação.
- `ffprobe` identificou H.264, 1280×720, 30/1 FPS, 733 quadros e duração de 24,433 s na gravação. A duração inclui a janela de preparação/encerramento do OBS em torno da fonte configurada para 18 s.
- A comparação de hashes de 24 quadros amostrados em intervalos de um segundo encontrou 19 quadros distintos. Isso confirma conteúdo variável no arquivo recebido pelo OBS sem exibir nem guardar uma captura de tela.
- Estatísticas globais do OBS durante o teste: aproximadamente 30 FPS e `outputSkippedFrames=0`; não são métricas isoladas da fonte.
- Telemetria do Android registrou entrada de 1280×720, saída aberta e em streaming durante a execução e 480 submissões de quadros à superfície do encoder. `output_open=false`/`output_streaming=false` só apareceu após o encerramento normal da fonte/remetente.

## Conclusão e limites

O fluxo sintético PC → NX809J → gravação OBS funcionou durante toda a fonte de 18 s e produziu conteúdo de vídeo variável em H.264 1280×720/30. Isso fecha a lacuna da sonda inicial, cuja cena OBS havia sido removida antes do fim do fluxo. Ainda faltam timestamps correlacionados para medir latência ponta a ponta, recuperação após uma queda provocada e uma decisão/medição de áudio; por isso `SPIKE-04` permanece aberto. A prévia não foi capturada, a câmera externa não foi usada e a evidência não demonstra suporte físico à EMEET S600L.

O MP4 foi usado apenas para extrair metadados e hashes de quadros e depois removido. A cena/fonte temporária foi removida, a cena anterior foi restaurada, o WebSocket de controle voltou a desligado (porta padrão 4455, autenticação ligada) e a opção USB `stay-on` foi restaurada a desligado. Nenhuma regra de Firewall foi alterada.

## Reteste do APK 0.8.5 — 2026-12-02

- FFmpeg 9.1 gerou `testsrc2` H.264/MPEG-TS 1280×720/30 por 18 s e enviou 539 quadros ao listener Android `38627`. Uma tentativa anterior na porta `38827` não completou handshake; a causa não foi determinada.
- O NX809J aceitou o handshake SRT versão 5, recebeu pacotes de 1316 bytes e reportou vídeo 1280×720. Os contadores chegaram a 480 quadros decodificados e submetidos ao encoder; o StreamPack registrou `output_open=true` e `output_streaming=true` durante a sessão. A sessão terminou junto com o emissor sintético.
- A Media Source isolada do OBS escutou em `38828`. `ffprobe` encontrou H.264 1280×720/30, 1556 quadros e 51,867 s, duração maior que a fonte de 18 s. Em 52 amostras por segundo, 29 hashes foram distintos. O MP4 incluía AAC das entradas globais configuradas no OBS, então foi excluído como artefato e apagado, assim como os dois MP4 temporários de tentativas anteriores.
- O teste foi sintético. Não valida webcam USB física, áudio, sincronismo, latência correlacionada ou recuperação após queda. A cena OBS original foi restaurada; a cena isolada de teste foi mantida. O telefone voltou a suspender e não foi desbloqueado por automação.
