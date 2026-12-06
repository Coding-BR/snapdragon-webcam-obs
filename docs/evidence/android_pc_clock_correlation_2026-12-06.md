# Correlação temporal dos diagnósticos Android e PC — 2026-12-06

## Método implementado

Os harnesses sintético e físico agora coletam sete amostras de relógio no começo e no fim da janela. Para reduzir o custo de iniciar ADB, as consultas usam um único processo `adb shell -T` persistente e enviam `date +%s%3N` pela entrada padrão. Cada resposta é envolvida por leituras de `Stopwatch.GetTimestamp()` no PC. O harness escolhe o menor RTT de cada grupo, interpola o epoch em milissegundos do Android para QPC do PC e registra uma incerteza conservadora de metade do RTT mais 1 ms de quantização.

O arquivo local `android_pc_clock_correlation.csv` correlaciona:

- `player_buffered_duration_ms` e o buffer observado pelo LoadControl;
- estatísticas SRT de entrada e saída, incluindo RTT, fila e contadores;
- `frame_timing`, preservando também `elapsed_realtime_ns` do Android;
- p50/p95 da idade dos quadros retornados numa janela de ±1 segundo do evento.

O mapeamento usa os dois pontos de calibração e é rejeitado se o intervalo não for positivo ou se o desvio aparente entre relógios exceder 1%. A incerteza não transforma correlação temporal em prova de causalidade: buffers e RTT próximos a um pico ainda precisam ser interpretados junto da série de idade e repetidos em ensaios controlados.

## Verificações feitas

- PowerShell 5.1 analisou os três scripts alterados sem erros de sintaxe; `git diff --check` passou.
- Uma verificação sintética local conferiu três tipos de linha (buffer do player, estatística SRT e `frame_timing`) e calculou corretamente a janela de idades conhecida.
- Duas calibrações somente de relógio, sem iniciar o app ou abrir câmera, executaram sete consultas cada ao NX809J conectado por ADB. As amostras selecionadas tiveram RTT de **28,84 ms** e **28,58 ms**, com incertezas estimadas de **±15,42 ms** e **±15,29 ms**. Uma sonda anterior que iniciava um processo `adb shell` por consulta chegou a 127,27 ms de RTT; o shell persistente reduziu esse custo.

Esses números verificam o transporte da leitura do relógio, não medem vídeo nem latência do aplicativo. O NX809J estava bloqueado nesta verificação; nenhum fluxo de câmera ou mídia foi iniciado e nenhuma tarefa do plano foi marcada. O total continua **10/87**. A primeira execução sintética/física posterior precisa confirmar os valores de correlação sob streaming; a webcam permanece conectada somente ao PC.
