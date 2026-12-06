[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$PcAddress,
    [string]$Serial,
    [ValidateRange(1, 65535)]
    [int]$InputPort = 39712,
    [ValidateRange(1, 65535)]
    [int]$OutputPort = 39713,
    [ValidateRange(12, 120)]
    [int]$DurationSeconds = 24,
    [ValidateRange(20, 5000)]
    [int]$LatencyMilliseconds = 30,
    [string]$FfmpegPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'frame_latency_metrics.ps1')

$packageName = 'com.codingbr.snapdragonweblab'
$activityName = "$packageName/.MainActivity"
$debugAction = "$packageName.DEBUG_CONNECT"
$inputExtra = 'debug_input_endpoint'
$outputExtra = 'debug_output_endpoint'
$frameWidth = 264
$frameHeight = 32
$frameBytes = $frameWidth * $frameHeight

if (-not ('SnapdragonLatency.FrameReader' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Concurrent;
using System.Diagnostics;
using System.IO;
using System.Threading;
using System.Threading.Tasks;

namespace SnapdragonLatency {
    public sealed class FrameSample {
        public int FrameId { get; private set; }
        public long ReturnQpc { get; private set; }
        public FrameSample(int frameId, long returnQpc) { FrameId = frameId; ReturnQpc = returnQpc; }
    }

    public sealed class FrameReader {
        private readonly Stream stream;
        private readonly int frameWidth;
        private readonly int frameBytes;
        private readonly CancellationTokenSource cancellation = new CancellationTokenSource();
        private readonly ConcurrentQueue<FrameSample> samples = new ConcurrentQueue<FrameSample>();
        private Task worker;

        public FrameReader(Stream input, int width, int height) {
            stream = input;
            frameWidth = width;
            frameBytes = checked(width * height);
        }

        public void Start() { worker = Task.Run((Action)ReadFrames); }

        private void ReadFrames() {
            var frame = new byte[frameBytes];
            try {
                while (!cancellation.IsCancellationRequested) {
                    int offset = 0;
                    while (offset < frameBytes) {
                        int count = stream.ReadAsync(frame, offset, frameBytes - offset, cancellation.Token)
                            .GetAwaiter().GetResult();
                        if (count <= 0) return;
                        offset += count;
                    }
                    int frameId = 0;
                    for (int bit = 0; bit < 16; bit++) {
                        int pixelIndex = (16 * frameWidth) + 7 + (16 * bit);
                        if (frame[pixelIndex] >= 128) frameId |= (1 << bit);
                    }
                    samples.Enqueue(new FrameSample(frameId, Stopwatch.GetTimestamp()));
                }
            } catch (OperationCanceledException) { }
              catch (IOException) { }
              catch (ObjectDisposedException) { }
        }

        public FrameSample[] GetSamples() { return samples.ToArray(); }

        public void Stop() {
            cancellation.Cancel();
            if (worker != null) { try { worker.Wait(5000); } catch (AggregateException) { } }
        }
    }
}
'@
}

function Invoke-Adb([string[]]$Arguments) {
    $adbArguments = @()
    if ($Serial) { $adbArguments += @('-s', $Serial) }
    $adbArguments += $Arguments
    $output = & adb @adbArguments 2>&1
    if ($LASTEXITCODE -ne 0) { throw "ADB failed ($LASTEXITCODE): $($output -join "`n")" }
    return ($output | ForEach-Object { $_.ToString() }) -join "`n"
}

function Stop-ProcessTree([System.Diagnostics.Process]$Process) {
    if ($Process -and -not $Process.HasExited) {
        try { $Process.Kill($true) } catch { Stop-Process -Id $Process.Id -Force -ErrorAction SilentlyContinue }
        [void]$Process.WaitForExit(5000)
    }
}

function Get-Percentile([double[]]$Values, [double]$Percentile) {
    if (-not $Values.Count) { return $null }
    $sorted = @($Values | Sort-Object)
    $index = [int][Math]::Floor(($sorted.Count - 1) * $Percentile)
    return [double]$sorted[$index]
}

function ConvertTo-WindowsCommandLineArgument([string]$Value) {
    $builder = [System.Text.StringBuilder]::new()
    [void]$builder.Append([char]34)
    $backslashes = 0
    foreach ($character in $Value.ToCharArray()) {
        if ($character -eq [char]92) {
            $backslashes++
            continue
        }
        if ($character -eq [char]34) {
            for ($index = 0; $index -lt (2 * $backslashes + 1); $index++) {
                [void]$builder.Append([char]92)
            }
            [void]$builder.Append([char]34)
        } else {
            for ($index = 0; $index -lt $backslashes; $index++) {
                [void]$builder.Append([char]92)
            }
            [void]$builder.Append($character)
        }
        $backslashes = 0
    }
    for ($index = 0; $index -lt (2 * $backslashes); $index++) {
        [void]$builder.Append([char]92)
    }
    [void]$builder.Append([char]34)
    return $builder.ToString()
}

$parsedAddress = $null
if (-not [System.Net.IPAddress]::TryParse($PcAddress, [ref]$parsedAddress) -or
    $parsedAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
    throw 'PcAddress must be the PC private IPv4 address reachable by the phone.'
}
$octets = $PcAddress.Split('.') | ForEach-Object { [int]$_ }
if (-not ($octets[0] -eq 10 -or
    ($octets[0] -eq 172 -and $octets[1] -ge 16 -and $octets[1] -le 31) -or
    ($octets[0] -eq 192 -and $octets[1] -eq 168))) {
    throw 'PcAddress must be an RFC1918 private IPv4 address.'
}
if ($InputPort -eq $OutputPort) { throw 'InputPort and OutputPort must differ.' }
if (-not (Get-Command adb -ErrorAction SilentlyContinue)) { throw 'ADB was not found in PATH.' }
if (-not $FfmpegPath) { $FfmpegPath = (Get-Command ffmpeg -ErrorAction Stop).Source }
if (-not (Test-Path -LiteralPath $FfmpegPath -PathType Leaf)) { throw 'FFmpeg executable was not found.' }

$deviceLines = @(& adb devices | Where-Object { $_ -match '^\S+\s+device$' })
if ($LASTEXITCODE -ne 0) { throw 'Could not enumerate ADB devices.' }
$deviceSerials = @($deviceLines | ForEach-Object { ($_ -split '\s+')[0] })
if (-not $Serial) {
    if ($deviceSerials.Count -ne 1) { throw "Connect one authorized phone or specify -Serial. Found $($deviceSerials.Count)." }
    $Serial = $deviceSerials[0]
} elseif ($Serial -notin $deviceSerials) {
    throw "ADB device '$Serial' is not connected and authorized."
}

$windowState = Invoke-Adb @('shell', 'dumpsys', 'window')
if ($windowState -match 'mDreamingLockscreen=true|mShowingLockscreen=true') {
    throw 'Unlock the NX809J manually before the synthetic latency run.'
}
if ($windowState -notmatch 'mDreamingLockscreen=false|mShowingLockscreen=false') {
    throw 'Could not verify that the NX809J is unlocked.'
}
[void](Invoke-Adb @('shell', 'run-as', $packageName, 'id'))
[void](Invoke-Adb @('shell', 'run-as', $packageName, 'rm', '-f', 'files/srt_diagnostics.log'))

$testDirectory = Join-Path $env:TEMP ("snapdragon-latency-" + [guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $testDirectory)
$agentStdout = Join-Path $testDirectory 'agent.stdout.log'
$agentStderr = Join-Path $testDirectory 'agent.stderr.log'
$phoneLogPath = Join-Path $testDirectory 'phone.srt_diagnostics.log'
$latencyMicroseconds = $LatencyMilliseconds * 1000
$inputUrl = "srt://${PcAddress}:${InputPort}?mode=caller&latency=${latencyMicroseconds}&payload_size=1316&transtype=live&messageapi=1"
$outputUrl = "srt://${PcAddress}:${OutputPort}?mode=caller&latency=${latencyMicroseconds}&payload_size=1316&transtype=live&messageapi=1"
$receiverUrl = "srt://${PcAddress}:${OutputPort}?mode=listener&latency=${latencyMicroseconds}&payload_size=1316&transtype=live&messageapi=1"
$receiver = $null
$agent = $null
$frameReader = $null
$activityStarted = $false
$frameSamples = @()

try {
    Write-Host "Synthetic-only latency measurement; no webcam, audio, screen capture, or media file. Logs: $testDirectory"
    Write-Host "SRT latency configured per leg: ${LatencyMilliseconds} ms; target ${DurationSeconds} s."

    $receiverInfo = [System.Diagnostics.ProcessStartInfo]::new()
    $receiverInfo.FileName = $FfmpegPath
    $receiverInfo.UseShellExecute = $false
    $receiverInfo.CreateNoWindow = $true
    $receiverInfo.RedirectStandardOutput = $true
    $receiverInfo.RedirectStandardError = $true
    $receiverArguments = @(
        '-hide_banner', '-nostats', '-loglevel', 'info', '-fflags', '+nobuffer', '-flags', 'low_delay',
        '-i', $receiverUrl,
        '-vf', 'crop=264:32:32:96,format=gray',
        '-an', '-fps_mode', 'passthrough', '-pix_fmt', 'gray', '-f', 'rawvideo', 'pipe:1'
    )
    $receiverInfo.Arguments = ($receiverArguments | ForEach-Object {
        ConvertTo-WindowsCommandLineArgument ([string]$_)
    }) -join ' '
    $receiver = [System.Diagnostics.Process]::new()
    $receiver.StartInfo = $receiverInfo
    if (-not $receiver.Start()) { throw 'Could not start the local SRT return receiver.' }
    $receiverStderrTask = $receiver.StandardError.ReadToEndAsync()
    $frameReader = [SnapdragonLatency.FrameReader]::new($receiver.StandardOutput.BaseStream, $frameWidth, $frameHeight)
    $frameReader.Start()
    Start-Sleep -Milliseconds 700
    if ($receiver.HasExited) { throw 'The local SRT return receiver exited before the test started.' }

    $agentScript = Join-Path $PSScriptRoot 'pc_agent.ps1'
    $agentArguments = @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $agentScript,
        '-Mode', 'synthetic', '-TransportMode', 'listener',
        '-BindAddress', $PcAddress, '-Port', "$InputPort",
        '-LatencyMilliseconds', "$LatencyMilliseconds",
        '-RunDurationSeconds', "$($DurationSeconds + 60)", '-TraceFrames'
    )
    $agent = Start-Process -FilePath (Get-Command powershell.exe -ErrorAction Stop).Source `
        -ArgumentList $agentArguments -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput $agentStdout -RedirectStandardError $agentStderr
    Start-Sleep -Milliseconds 700
    $agent.Refresh()
    if ($agent.HasExited) { throw "Synthetic source exited early; inspect $agentStderr" }

    $remoteCommand = "am start -n $activityName -a $debugAction --es $inputExtra '$inputUrl' --es $outputExtra '$outputUrl'"
    [void](Invoke-Adb @('shell', $remoteCommand))
    $activityStarted = $true
    $launchClock = [System.Diagnostics.Stopwatch]::StartNew()
    $firstReturnSeen = $false
    while (-not $receiver.HasExited -and $launchClock.Elapsed.TotalSeconds -lt 20) {
        if (@($frameReader.GetSamples()).Count -gt 0) {
            $firstReturnSeen = $true
            break
        }
        Start-Sleep -Milliseconds 100
        $receiver.Refresh()
    }
    if (-not $firstReturnSeen) { throw 'Android did not return a video frame to the PC within 20 seconds.' }
    Write-Host ("First returned frame arrived {0:F1}s after app launch; starting the {1}-second measurement window." -f $launchClock.Elapsed.TotalSeconds, $DurationSeconds)
    $measurementClock = [System.Diagnostics.Stopwatch]::StartNew()
    while (-not $receiver.HasExited -and $measurementClock.Elapsed.TotalSeconds -lt $DurationSeconds) {
        Start-Sleep -Milliseconds 100
        $receiver.Refresh()
    }
    if (-not $receiver.HasExited) {
        Write-Host "Measurement window ended with the SRT listener still open; stopping only the local receiver after $DurationSeconds seconds."
        Stop-ProcessTree $receiver
    }
    $frameReader.Stop()
    $frameSamples = @($frameReader.GetSamples())
    $receiverStderr = $receiverStderrTask.GetAwaiter().GetResult()
    $receiverStderrPath = Join-Path $testDirectory 'receiver.stderr.log'
    Set-Content -LiteralPath $receiverStderrPath -Value $receiverStderr -Encoding UTF8
    $receiverVideoMetadata = @($receiverStderr -split "`r?`n" | Where-Object { $_ -match 'Stream #0:\d+.*?Video:' } | Select-Object -First 1)
    if ($receiverVideoMetadata.Count) { Write-Host "Return stream metadata: $($receiverVideoMetadata[0].Trim())" }
    if (-not $agent.HasExited) {
        Stop-Process -Id $agent.Id -Force -ErrorAction SilentlyContinue
        [void]$agent.WaitForExit(5000)
    }
    $phoneLog = Invoke-Adb @('shell', 'run-as', $packageName, 'cat', 'files/srt_diagnostics.log')
    Set-Content -LiteralPath $phoneLogPath -Value $phoneLog -Encoding UTF8
    $agentLog = if (Test-Path -LiteralPath $agentStdout) { Get-Content -LiteralPath $agentStdout -Raw } else { '' }

    $sourceEvents = [System.Collections.Generic.Dictionary[int, System.Collections.Generic.List[long]]]::new()
    foreach ($match in [regex]::Matches($agentLog, 'source_frame_qpc=(\d+)\s+frame_id=(\d+)')) {
        $id = [int]$match.Groups[2].Value
        if (-not $sourceEvents.ContainsKey($id)) { $sourceEvents[$id] = [System.Collections.Generic.List[long]]::new() }
        $sourceEvents[$id].Add([long]$match.Groups[1].Value)
    }
    $latencySamplesMs = [System.Collections.Generic.List[double]]::new()
    $latencyRecords = [System.Collections.Generic.List[object]]::new()
    $seenFrames = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($sample in $frameSamples) {
        if (-not $sourceEvents.ContainsKey($sample.FrameId)) { continue }
        $matchingSourceQpc = @($sourceEvents[$sample.FrameId] | Where-Object { $_ -le $sample.ReturnQpc } | Sort-Object -Descending | Select-Object -First 1)
        if (-not $matchingSourceQpc.Count) { continue }
        $ageMs = ($sample.ReturnQpc - [long]$matchingSourceQpc[0]) * 1000.0 / [System.Diagnostics.Stopwatch]::Frequency
        $latencySamplesMs.Add($ageMs)
        $latencyRecords.Add([pscustomobject]@{ FrameId = $sample.FrameId; ReturnQpc = $sample.ReturnQpc; AgeMs = $ageMs })
        [void]$seenFrames.Add([string]$sample.FrameId)
    }
    Add-FrameDelayVariation -Records $latencyRecords.ToArray()

    $playerBuffers = [System.Collections.Generic.List[int]]::new()
    $loadControlBuffers = [System.Collections.Generic.List[int]]::new()
    foreach ($match in [regex]::Matches($phoneLog, 'player_buffered_duration_ms=(\d+) load_control_buffered_ms=(\d+)')) {
        $playerBuffers.Add([int]$match.Groups[1].Value)
        $loadControlBuffers.Add([int]$match.Groups[2].Value)
    }
    $srtDiagnosticSamples = @(Get-SrtDiagnosticSamples -DiagnosticLog $phoneLog)
    Write-SrtDiagnosticSummary -Samples $srtDiagnosticSamples -CsvPath (Join-Path $testDirectory 'srt_link_samples.csv')
    Write-Host "Returned marker frames sampled in memory: $($frameSamples.Count)"
    Write-Host "Unique frame IDs paired source → return: $($seenFrames.Count)"
    if ($latencySamplesMs.Count) {
        Write-Host ("Same-PC source-to-return age from paired frame markers (includes both SRT legs, Android decode/EGL/encode): n={0}; min={1:F1} ms; p50={2:F1} ms; p95={3:F1} ms; max={4:F1} ms" -f $latencySamplesMs.Count, (($latencySamplesMs | Measure-Object -Minimum).Minimum), (Get-Percentile $latencySamplesMs.ToArray() 0.50), (Get-Percentile $latencySamplesMs.ToArray() 0.95), (($latencySamplesMs | Measure-Object -Maximum).Maximum))
        $variationSamplesMs = [double[]]@($latencyRecords | Where-Object { $null -ne $_.FrameDelayVariationMs } | ForEach-Object { [double]$_.FrameDelayVariationMs })
        if ($variationSamplesMs.Count) {
            $finalVariationEwmaMs = [double]$latencyRecords[$latencyRecords.Count - 1].FrameDelayVariationEwmaMs
            Write-Host ("Frame-to-frame delay variation (absolute change in source-to-return age; full pipeline, not network-only jitter): n={0}; p50={1:F2} ms; p95={2:F2} ms; final EWMA={3:F2} ms" -f $variationSamplesMs.Count, (Get-Percentile $variationSamplesMs 0.50), (Get-Percentile $variationSamplesMs 0.95), $finalVariationEwmaMs)
        }
        $firstReturnQpc = $latencyRecords[0].ReturnQpc
        $latencyRecords | ForEach-Object {
            $_ | Add-Member -NotePropertyName ElapsedSeconds -NotePropertyValue ([Math]::Round(($_.ReturnQpc - $firstReturnQpc) / [System.Diagnostics.Stopwatch]::Frequency, 2))
        }
        $latencyCsvPath = Join-Path $testDirectory 'latency_samples.csv'
        $csvRecords = foreach ($record in $latencyRecords) {
            $variationText = ''
            $variationEwmaText = ''
            if ($null -ne $record.FrameDelayVariationMs) {
                $variationText = ([double]$record.FrameDelayVariationMs).ToString('F2', [System.Globalization.CultureInfo]::InvariantCulture)
            }
            if ($null -ne $record.FrameDelayVariationEwmaMs) {
                $variationEwmaText = ([double]$record.FrameDelayVariationEwmaMs).ToString('F2', [System.Globalization.CultureInfo]::InvariantCulture)
            }
            [pscustomobject]@{
                FrameId = $record.FrameId
                ElapsedSeconds = ([double]$record.ElapsedSeconds).ToString('F2', [System.Globalization.CultureInfo]::InvariantCulture)
                AgeMs = ([double]$record.AgeMs).ToString('F2', [System.Globalization.CultureInfo]::InvariantCulture)
                FrameDelayVariationMs = $variationText
                FrameDelayVariationEwmaMs = $variationEwmaText
            }
        }
        $csvRecords | Export-Csv -NoTypeInformation -Delimiter ';' -Encoding UTF8 $latencyCsvPath
        foreach ($window in ($latencyRecords | Group-Object { [int][Math]::Floor($_.ElapsedSeconds / 4) })) {
            $windowValues = [double[]]@($window.Group | ForEach-Object { $_.AgeMs })
            Write-Host ("Age window {0}-{1} s: n={2}; p50={3:F1} ms; p95={4:F1} ms" -f ([int]$window.Name * 4), (([int]$window.Name + 1) * 4), $windowValues.Count, (Get-Percentile $windowValues 0.50), (Get-Percentile $windowValues 0.95))
        }
        Write-Host "Marker timing samples: $latencyCsvPath"
    }
    if ($playerBuffers.Count) {
        Write-Host ("Android player buffered-duration diagnostic: n={0}; p50={1} ms; p95={2} ms; LoadControl p50={3} ms; p95={4} ms" -f $playerBuffers.Count, (Get-Percentile ($playerBuffers.ToArray() | ForEach-Object { [double]$_ }) 0.50), (Get-Percentile ($playerBuffers.ToArray() | ForEach-Object { [double]$_ }) 0.95), (Get-Percentile ($loadControlBuffers.ToArray() | ForEach-Object { [double]$_ }) 0.50), (Get-Percentile ($loadControlBuffers.ToArray() | ForEach-Object { [double]$_ }) 0.95))
    }
    Write-Host "Source frame events: $($sourceEvents.Values | ForEach-Object Count | Measure-Object -Sum | Select-Object -ExpandProperty Sum)"
    Write-Host "Local evidence files: $testDirectory"

    if ($latencySamplesMs.Count -lt 60 -or $seenFrames.Count -lt 60) {
        throw 'Too few returned frame markers paired with source events; latency is inconclusive. Inspect local evidence before tuning buffers.'
    }
} finally {
    if ($activityStarted) { try { [void](Invoke-Adb @('shell', 'am', 'force-stop', $packageName)) } catch { } }
    if ($agent -and -not $agent.HasExited) { Stop-ProcessTree $agent }
    if ($receiver -and -not $receiver.HasExited) { Stop-ProcessTree $receiver }
    if ($frameReader) { $frameReader.Stop() }
}
