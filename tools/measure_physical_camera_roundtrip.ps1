[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$PcAddress,
    [Parameter(Mandatory = $true)]
    [string]$DeviceId,
    [string]$Serial,
    [ValidateRange(1, 65535)]
    [int]$InputPort = 39712,
    [ValidateRange(1, 65535)]
    [int]$OutputPort = 39713,
    [ValidateRange(10, 600)]
    [int]$DurationSeconds = 30,
    [ValidateRange(160, 3840)]
    [int]$Width = 1280,
    [ValidateRange(120, 2160)]
    [int]$Height = 720,
    [ValidateRange(1, 60)]
    [int]$Fps = 30,
    [ValidateSet('auto', 'libx264', 'h264_amf', 'h264_mf')]
    [string]$VideoEncoder = 'auto',
    [ValidateSet(0, 180)]
    [int]$CameraRotationDegrees = 0,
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
$originalStayOn = $null
$stayOnChanged = $false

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
    $previousErrorActionPreference = $ErrorActionPreference
    try {
        # PowerShell 7 can turn any native stderr line, including an adb
        # warning with exit code 0, into a terminating NativeCommandError.
        $ErrorActionPreference = 'Continue'
        $output = & adb @adbArguments 2>&1
        $adbExitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previousErrorActionPreference
    }
    if ($adbExitCode -ne 0) { throw "ADB failed ($adbExitCode): $($output -join "`n")" }
    return ($output | ForEach-Object { $_.ToString() }) -join "`n"
}

function Stop-ProcessTree([System.Diagnostics.Process]$Process) {
    if ($Process -and -not $Process.HasExited) {
        try { $Process.Kill($true) } catch { Stop-Process -Id $Process.Id -Force -ErrorAction SilentlyContinue }
        [void]$Process.WaitForExit(5000)
    }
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

function Get-Percentile([double[]]$Values, [double]$Percentile) {
    if (-not $Values.Count) { return $null }
    $sorted = @($Values | Sort-Object)
    $index = [int][Math]::Floor(($sorted.Count - 1) * $Percentile)
    return [double]$sorted[$index]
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
    throw 'Unlock the NX809J manually before starting the physical camera round-trip.'
}
if ($windowState -notmatch 'mDreamingLockscreen=false|mShowingLockscreen=false') {
    throw 'Could not verify that the NX809J is unlocked.'
}
$packageInfo = Invoke-Adb @('shell', 'dumpsys', 'package', $packageName)
$buildConfigPath = Join-Path $PSScriptRoot '..\app\build.gradle.kts'
if (-not (Test-Path -LiteralPath $buildConfigPath -PathType Leaf)) {
    throw "Android build configuration was not found: $buildConfigPath"
}
$buildConfig = [System.IO.File]::ReadAllText((Resolve-Path -LiteralPath $buildConfigPath).Path)
$expectedVersionNameMatch = [regex]::Match($buildConfig, '(?m)^\s*versionName\s*=\s*"([^"]+)"')
$expectedVersionCodeMatch = [regex]::Match($buildConfig, '(?m)^\s*versionCode\s*=\s*(\d+)')
$installedVersionNameMatch = [regex]::Match($packageInfo, '(?m)^\s*versionName=([^\s]+)')
$installedVersionCodeMatch = [regex]::Match($packageInfo, '(?m)^\s*versionCode=(\d+)')
if (-not $expectedVersionNameMatch.Success -or -not $expectedVersionCodeMatch.Success) {
    throw "Could not read versionName/versionCode from $buildConfigPath"
}
if (-not $installedVersionNameMatch.Success -or -not $installedVersionCodeMatch.Success -or
    $installedVersionNameMatch.Groups[1].Value -ne $expectedVersionNameMatch.Groups[1].Value -or
    $installedVersionCodeMatch.Groups[1].Value -ne $expectedVersionCodeMatch.Groups[1].Value) {
    $installedVersion = if ($installedVersionNameMatch.Success -and $installedVersionCodeMatch.Success) {
        "$($installedVersionNameMatch.Groups[1].Value) (versionCode $($installedVersionCodeMatch.Groups[1].Value))"
    } else { 'unknown' }
    throw "Install Snapdragon Webcam Lab $($expectedVersionNameMatch.Groups[1].Value) (versionCode $($expectedVersionCodeMatch.Groups[1].Value)) before this test; installed version is $installedVersion."
}
[void](Invoke-Adb @('shell', 'run-as', $packageName, 'id'))
[void](Invoke-Adb @('shell', 'run-as', $packageName, 'rm', '-f', 'files/srt_diagnostics.log'))

$testDirectory = Join-Path $env:TEMP ("snapdragon-physical-camera-" + [guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $testDirectory)
$receiverStderr = Join-Path $testDirectory 'receiver.stderr.log'
$agentStdout = Join-Path $testDirectory 'agent.stdout.log'
$agentStderr = Join-Path $testDirectory 'agent.stderr.log'
$phoneLogPath = Join-Path $testDirectory 'phone.srt_diagnostics.log'
$latencyMicroseconds = $LatencyMilliseconds * 1000
$receiverUrl = "srt://${PcAddress}:${OutputPort}?mode=listener&latency=${latencyMicroseconds}&payload_size=1316&transtype=live&messageapi=1"
$inputUrl = "srt://${PcAddress}:${InputPort}?mode=caller&latency=${latencyMicroseconds}&payload_size=1316&transtype=live&messageapi=1"
$outputUrl = "srt://${PcAddress}:${OutputPort}?mode=caller&latency=${latencyMicroseconds}&payload_size=1316&transtype=live&messageapi=1"
$receiver = $null
$agent = $null
$frameReader = $null
$frameSamples = @()
$activityStarted = $false
$clockCalibrationStart = $null
$clockCalibrationEnd = $null

try {
    $stayOnSetting = Invoke-Adb @('shell', 'settings', 'get', 'global', 'stay_on_while_plugged_in')
    if ($stayOnSetting -notmatch '^\d+$') { throw "Unexpected stay_on_while_plugged_in value: $stayOnSetting" }
    $originalStayOn = [int]$stayOnSetting
    $testStayOn = $originalStayOn -bor 2
    if ($testStayOn -ne $originalStayOn) {
        $stayOnChanged = $true
        [void](Invoke-Adb @('shell', 'settings', 'put', 'global', 'stay_on_while_plugged_in', "$testStayOn"))
    }
    Write-Host "Physical webcam latency measurement; webcam stays connected to PC; video/audio are discarded; diagnostic marker is overlaid only in memory; logs: $testDirectory"
    Write-Host "Camera ID: $DeviceId; requested mode ${Width}x${Height}@${Fps}; encoder $VideoEncoder; PC-side rotation ${CameraRotationDegrees} degrees; SRT ${LatencyMilliseconds} ms per leg."

    $receiverInfo = [System.Diagnostics.ProcessStartInfo]::new()
    $receiverInfo.FileName = $FfmpegPath
    $receiverInfo.UseShellExecute = $false
    $receiverInfo.CreateNoWindow = $true
    $receiverInfo.RedirectStandardOutput = $true
    $receiverInfo.RedirectStandardError = $true
    $receiverArguments = @(
        '-hide_banner', '-nostats', '-loglevel', 'info', '-fflags', '+nobuffer', '-flags', 'low_delay', '-i', $receiverUrl,
        '-map', '0:v:0', '-vf', 'crop=264:32:32:96,format=gray,showinfo',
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
        '-Mode', 'camera', '-TransportMode', 'listener', '-BindAddress', $PcAddress,
        '-Port', "$InputPort", '-DeviceId', $DeviceId, '-Width', "$Width", '-Height', "$Height",
        '-Fps', "$Fps", '-VideoEncoder', "$VideoEncoder", '-CameraRotationDegrees', "$CameraRotationDegrees",
        '-LatencyMilliseconds', "$LatencyMilliseconds", '-RunDurationSeconds', "$($DurationSeconds + 60)",
        '-ReconnectAttempts', '0', '-TraceFrames'
    )
    $agent = Start-Process -FilePath (Get-Command powershell.exe -ErrorAction Stop).Source `
        -ArgumentList $agentArguments -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput $agentStdout -RedirectStandardError $agentStderr
    $agentReadyClock = [System.Diagnostics.Stopwatch]::StartNew()
    $agentReady = $false
    while ($agentReadyClock.Elapsed.TotalSeconds -lt 15) {
        $agent.Refresh()
        if ($agent.HasExited) { throw "Physical camera source exited before opening SRT; inspect $agentStderr" }
        if ((Test-Path -LiteralPath $agentStdout -PathType Leaf) -and
            (Select-String -LiteralPath $agentStdout -SimpleMatch -Quiet 'Input #0, dshow')) {
            $agentReady = $true
            break
        }
        Start-Sleep -Milliseconds 100
    }
    if (-not $agentReady) { throw "DirectShow did not open the physical camera within 15 seconds; inspect $agentStdout" }

    $clockCalibrationStart = Get-AndroidPcClockCalibration -Serial $Serial
    $launchClock = [System.Diagnostics.Stopwatch]::StartNew()
    $remoteCommand = "am start -n $activityName -a $debugAction --es $inputExtra '$inputUrl' --es $outputExtra '$outputUrl'"
    [void](Invoke-Adb @('shell', $remoteCommand))
    $activityStarted = $true
    $streamReadyClock = [System.Diagnostics.Stopwatch]::StartNew()
    $expectedInputSize = [regex]::Escape("${Width}x${Height}")
    $streamReady = $false
    while ($streamReadyClock.Elapsed.TotalSeconds -lt 20) {
        try {
            $streamProbe = Invoke-Adb @('shell', 'run-as', $packageName, 'cat', 'files/srt_diagnostics.log')
        } catch {
            if ($_.Exception.Message -match 'No such file or directory') {
                Start-Sleep -Milliseconds 500
                continue
            }
            throw
        }
        if ($streamProbe -match "input_video_size=$expectedInputSize" -and
            $streamProbe -match 'output_streaming value=true' -and
            $streamProbe -match 'encoder_surface_frame_submitted count=[1-9]\d*') {
            $streamReady = $true
            break
        }
        Start-Sleep -Milliseconds 500
    }
    if (-not $streamReady) { throw "Android did not report live SRT input/output within 20 seconds; inspect $phoneLogPath" }
    $firstReturnClock = [System.Diagnostics.Stopwatch]::StartNew()
    $firstReturnSeen = $false
    while ($firstReturnClock.Elapsed.TotalSeconds -lt 20) {
        if (@($frameReader.GetSamples()).Count -gt 0) {
            $firstReturnSeen = $true
            break
        }
        Start-Sleep -Milliseconds 100
    }
    if (-not $firstReturnSeen) { throw 'Android reports streaming, but no returned video frame reached the PC within 20 seconds.' }
    $startupToFirstReturnSeconds = $launchClock.Elapsed.TotalSeconds
    Write-Host ("First returned camera frame arrived {0:F1}s after app launch; beginning the {1}-second measurement window." -f $startupToFirstReturnSeconds, $DurationSeconds)
    $measurementClock = [System.Diagnostics.Stopwatch]::StartNew()
    while ($measurementClock.Elapsed.TotalSeconds -lt $DurationSeconds) { Start-Sleep -Milliseconds 250 }

    $phoneLog = Invoke-Adb @('shell', 'run-as', $packageName, 'cat', 'files/srt_diagnostics.log')
    $clockCalibrationEnd = Get-AndroidPcClockCalibration -Serial $Serial
    Set-Content -LiteralPath $phoneLogPath -Value $phoneLog -Encoding UTF8
    $phoneHasInputResolution = $phoneLog -match "input_video_size=${Width}x${Height}"
    $phoneEncoderFrames = [regex]::Matches($phoneLog, 'encoder_surface_frame_submitted count=(\d+)')
    $phoneOutputOpen = $phoneLog -match 'output_open value=true'
    $phoneOutputStreaming = $phoneLog -match 'output_streaming value=true'
    $inputConnectRetries = [regex]::Matches($phoneLog, 'open_failed stage=caller_connect').Count
    $playerErrors = [regex]::Matches($phoneLog, 'player_error|output_start_failed|output_reconnect_exhausted').Count

    [void](Invoke-Adb @('shell', 'am', 'force-stop', $packageName))
    $activityStarted = $false
    Stop-ProcessTree $agent
    Stop-ProcessTree $receiver
    $frameReader.Stop()
    $frameSamples = @($frameReader.GetSamples())
    $receiverLog = $receiverStderrTask.GetAwaiter().GetResult()
    Set-Content -LiteralPath $receiverStderr -Value $receiverLog -Encoding UTF8
    $decodedFrames = [regex]::Matches($receiverLog, '(?m)Parsed_showinfo_\d+.*?\bn:\s*\d+\s+pts:\s*-?\d+\s+pts_time:(?<pts>-?\d+(?:\.\d+)?)')
    $receivedVideo = $receiverLog -match '(?im)Video:.*\bH\.264\b|Video:.*\bh264\b'
    $receivedResolution = $receiverLog -match "(?im)Video:.*\b${Width}x${Height}\b"
    $fatalReceiver = $receiverLog -match '(?im)(Conversion failed|Error while decoding|Error writing|Could not write|Failed to open|I/O error)'
    $mediaSpanSeconds = 0.0
    $receivedFps = 0.0
    if ($decodedFrames.Count -gt 1) {
        $firstPts = [double]::Parse($decodedFrames[0].Groups['pts'].Value, [System.Globalization.CultureInfo]::InvariantCulture)
        $lastPts = [double]::Parse($decodedFrames[$decodedFrames.Count - 1].Groups['pts'].Value, [System.Globalization.CultureInfo]::InvariantCulture)
        $mediaSpanSeconds = $lastPts - $firstPts
        if ($mediaSpanSeconds -gt 0) { $receivedFps = ($decodedFrames.Count - 1) / $mediaSpanSeconds }
    }

    $agentLog = if (Test-Path -LiteralPath $agentStdout -PathType Leaf) { Get-Content -LiteralPath $agentStdout -Raw } else { '' }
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
    $playerBuffers = [System.Collections.Generic.List[double]]::new()
    $loadControlBuffers = [System.Collections.Generic.List[double]]::new()
    foreach ($match in [regex]::Matches($phoneLog, 'player_buffered_duration_ms=(\d+) load_control_buffered_ms=(\d+)')) {
        $playerBuffers.Add([double]$match.Groups[1].Value)
        $loadControlBuffers.Add([double]$match.Groups[2].Value)
    }
    $srtDiagnosticSamples = @(Get-SrtDiagnosticSamples -DiagnosticLog $phoneLog)
    [void](Write-AndroidPcClockCorrelation `
        -DiagnosticLog $phoneLog `
        -StartCalibration $clockCalibrationStart `
        -EndCalibration $clockCalibrationEnd `
        -AgeRecords $latencyRecords.ToArray() `
        -CsvPath (Join-Path $testDirectory 'android_pc_clock_correlation.csv') `
        -NearbyWindowSeconds 1.0)

    Write-Host "Android input decoded at ${Width}x${Height}: $phoneHasInputResolution"
    Write-Host "Phone output opened/streaming: $phoneOutputOpen/$phoneOutputStreaming"
    Write-Host "Phone encoder progress samples: $($phoneEncoderFrames.Count)"
    Write-SrtDiagnosticSummary -Samples $srtDiagnosticSamples -CsvPath (Join-Path $testDirectory 'srt_link_samples.csv')
    Write-Host ("First returned frame after app launch: {0:F1}s" -f $startupToFirstReturnSeconds)
    Write-Host "Return marker frames sampled in memory: $($frameSamples.Count)"
    Write-Host "Unique source/return marker IDs paired: $($seenFrames.Count)"
    Write-Host ("Receiver decoded frames (marker crop only): {0} over {1:F2} media seconds (~{2:F2} FPS)" -f $decodedFrames.Count, $mediaSpanSeconds, $receivedFps)
    if ($latencySamplesMs.Count) {
        Write-Host ("Post-DirectShow source-to-return age (includes both SRT legs and Android processing; excludes webcam exposure/capture): n={0}; min={1:F1} ms; p50={2:F1} ms; p95={3:F1} ms; max={4:F1} ms" -f $latencySamplesMs.Count, (($latencySamplesMs | Measure-Object -Minimum).Minimum), (Get-Percentile $latencySamplesMs.ToArray() 0.50), (Get-Percentile $latencySamplesMs.ToArray() 0.95), (($latencySamplesMs | Measure-Object -Maximum).Maximum))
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
        Write-Host "Physical latency samples: $latencyCsvPath"
        foreach ($window in ($latencyRecords | Group-Object { [int][Math]::Floor($_.ElapsedSeconds / 4) })) {
            $windowValues = [double[]]@($window.Group | ForEach-Object { $_.AgeMs })
            Write-Host ("Age window {0}-{1}s: n={2}; p50={3:F1} ms; p95={4:F1} ms" -f ([int]$window.Name * 4), (([int]$window.Name + 1) * 4), $windowValues.Count, (Get-Percentile $windowValues 0.50), (Get-Percentile $windowValues 0.95))
        }
        $steadyValues = [double[]]@($latencyRecords | Where-Object { $_.ElapsedSeconds -ge 8 -and $_.ElapsedSeconds -lt 24 } | ForEach-Object { $_.AgeMs })
        if ($steadyValues.Count) {
            Write-Host ("Steady age window 8-24s: n={0}; p50={1:F1} ms; p95={2:F1} ms" -f $steadyValues.Count, (Get-Percentile $steadyValues 0.50), (Get-Percentile $steadyValues 0.95))
        }
    }
    if ($playerBuffers.Count) {
        Write-Host ("Android player buffered duration: n={0}; p50={1:F0} ms; p95={2:F0} ms; LoadControl p50={3:F0} ms; p95={4:F0} ms" -f $playerBuffers.Count, (Get-Percentile $playerBuffers.ToArray() 0.50), (Get-Percentile $playerBuffers.ToArray() 0.95), (Get-Percentile $loadControlBuffers.ToArray() 0.50), (Get-Percentile $loadControlBuffers.ToArray() 0.95))
    }
    Write-Host "PC source trace events: $(($sourceEvents.Values | ForEach-Object Count | Measure-Object -Sum).Sum)"
    if ($latencySamplesMs.Count) {
        Write-Host "Physical p95 target <=250 ms met: $((Get-Percentile $latencySamplesMs.ToArray() 0.95) -le 250)"
    }
    Write-Host "Receiver saw H.264 at requested resolution: $($receivedVideo -and $receivedResolution)"
    Write-Host "Initial PC-listener connect retries: $inputConnectRetries; player/output fatal diagnostics: $playerErrors; FFmpeg fatal errors: $fatalReceiver"
    Write-Host "Logs (diagnostics only, no image/audio): $testDirectory"

    if (-not $phoneHasInputResolution -or -not $phoneOutputOpen -or -not $phoneOutputStreaming -or
        $phoneEncoderFrames.Count -eq 0 -or $decodedFrames.Count -lt ($DurationSeconds * [Math]::Max(1, [int]($Fps * 0.5))) -or
        $latencySamplesMs.Count -lt 60 -or $seenFrames.Count -lt 60 -or
        $mediaSpanSeconds -lt ($DurationSeconds * 0.85) -or
        $receivedFps -lt ($Fps * 0.8) -or
        -not $receivedVideo -or -not $receivedResolution -or $playerErrors -gt 0 -or $fatalReceiver) {
        throw 'The physical camera did not complete a clean PC → NX809J → PC round-trip. Inspect the local diagnostic logs.'
    }
    Write-Host 'Physical camera round-trip passed; no media file was created.'
} finally {
    if ($activityStarted) { try { [void](Invoke-Adb @('shell', 'am', 'force-stop', $packageName)) } catch { } }
    Stop-ProcessTree $agent
    Stop-ProcessTree $receiver
    if ($frameReader) { $frameReader.Stop() }
    if ($stayOnChanged) {
        try {
            [void](Invoke-Adb @('shell', 'settings', 'put', 'global', 'stay_on_while_plugged_in', "$originalStayOn"))
            Write-Host "Restored stay_on_while_plugged_in=$originalStayOn"
        } catch { Write-Warning "Could not restore stay_on_while_plugged_in=$originalStayOn; restore it manually." }
    }
}
