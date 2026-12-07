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
    [ValidateRange(160, 3840)]
    [int]$Width = 1280,
    [ValidateRange(120, 2160)]
    [int]$Height = 720,
    [ValidateRange(1, 60)]
    [int]$Fps = 30,
    [ValidateRange(250, 50000)]
    [int]$VideoBitrateKbps = 1800,
    [ValidateRange(20, 5000)]
    [int]$LatencyMilliseconds = 30,
    [ValidateSet('srt', 'rtsp')]
    [string]$InputTransport = 'srt',
    [ValidateRange(1, 65535)]
    [int]$RtspPort = 8554,
    [ValidateRange(1, 65535)]
    [int]$RtspProxyPort = 8555,
    [string]$MediaMtxPath,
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
        public int FrameOrdinal { get; private set; }
        public FrameSample(int frameId, long returnQpc, int frameOrdinal) {
            FrameId = frameId;
            ReturnQpc = returnQpc;
            FrameOrdinal = frameOrdinal;
        }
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
            var frameOrdinal = 0;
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
                    samples.Enqueue(new FrameSample(frameId, Stopwatch.GetTimestamp(), frameOrdinal++));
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

function Test-TcpPortAvailable([string]$Address, [int]$Port) {
    $listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Parse($Address), $Port)
    try {
        $listener.Start()
        return $true
    } catch {
        return $false
    } finally {
        $listener.Stop()
    }
}

function Wait-TcpListener([string]$Address, [int]$Port, [System.Diagnostics.Process]$Process) {
    for ($attempt = 0; $attempt -lt 50; $attempt++) {
        if ($Process.HasExited) { throw "MediaMTX exited during startup (exit $($Process.ExitCode))." }
        $client = [System.Net.Sockets.TcpClient]::new()
        try {
            $connect = $client.ConnectAsync($Address, $Port)
            if ($connect.Wait(200) -and $client.Connected) { return }
        } catch {
        } finally {
            $client.Dispose()
        }
        Start-Sleep -Milliseconds 200
    }
    throw "MediaMTX did not open RTSP at ${Address}:$Port."
}

function Get-Sha256Hex([string]$Path) {
    $algorithm = [System.Security.Cryptography.SHA256]::Create()
    $stream = [System.IO.File]::OpenRead($Path)
    try {
        return [System.BitConverter]::ToString($algorithm.ComputeHash($stream)).Replace('-', '')
    } finally {
        $stream.Dispose()
        $algorithm.Dispose()
    }
}

function Start-RtspSdpNormalizationProxy([string]$BindAddress, [int]$ListenPort, [int]$UpstreamPort) {
    if (-not ('SnapdragonRtsp.SdpNormalizationProxy' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

namespace SnapdragonRtsp {
    public sealed class SdpNormalizationProxy : IDisposable {
        private readonly TcpListener listener;
        private readonly string upstreamAddress;
        private readonly int upstreamPort;
        private volatile bool stopping;

        public SdpNormalizationProxy(string bindAddress, int listenPort, string upstreamAddress, int upstreamPort) {
            listener = new TcpListener(IPAddress.Parse(bindAddress), listenPort);
            this.upstreamAddress = upstreamAddress;
            this.upstreamPort = upstreamPort;
        }

        public void Start() {
            listener.Start(8);
            Thread acceptThread = new Thread(AcceptLoop);
            acceptThread.IsBackground = true;
            acceptThread.Name = "snapdragon-rtsp-sdp-proxy";
            acceptThread.Start();
        }

        private void AcceptLoop() {
            while (!stopping) {
                try {
                    TcpClient downstream = listener.AcceptTcpClient();
                    downstream.NoDelay = true;
                    ThreadPool.QueueUserWorkItem(delegate(object state) { Handle((TcpClient)state); }, downstream);
                } catch (SocketException) {
                    if (!stopping) Thread.Sleep(50);
                } catch (ObjectDisposedException) {
                    return;
                }
            }
        }

        private void Handle(TcpClient downstream) {
            TcpClient upstream = new TcpClient();
            try {
                upstream.NoDelay = true;
                upstream.Connect(upstreamAddress, upstreamPort);
                NetworkStream clientStream = downstream.GetStream();
                NetworkStream serverStream = upstream.GetStream();
                Thread requestThread = new Thread(delegate() {
                    try { CopyRaw(clientStream, serverStream); } catch (IOException) { } catch (ObjectDisposedException) { }
                });
                requestThread.IsBackground = true;
                requestThread.Start();
                try { ForwardResponses(serverStream, clientStream); } catch (IOException) { } catch (ObjectDisposedException) { }
            } catch (SocketException) {
            } finally {
                try { downstream.Close(); } catch { }
                try { upstream.Close(); } catch { }
            }
        }

        private static void CopyRaw(Stream source, Stream destination) {
            byte[] buffer = new byte[16384];
            int count;
            while ((count = source.Read(buffer, 0, buffer.Length)) > 0) {
                destination.Write(buffer, 0, count);
                destination.Flush();
            }
        }

        private static bool ReadExactly(Stream stream, byte[] buffer, int offset, int count) {
            while (count > 0) {
                int read = stream.Read(buffer, offset, count);
                if (read <= 0) return false;
                offset += read;
                count -= read;
            }
            return true;
        }

        private static bool EndsWithHeaderTerminator(List<byte> bytes) {
            int count = bytes.Count;
            return count >= 4 && bytes[count - 4] == 13 && bytes[count - 3] == 10 &&
                bytes[count - 2] == 13 && bytes[count - 1] == 10;
        }

        private static void ForwardResponses(Stream source, Stream destination) {
            while (true) {
                int first = source.ReadByte();
                if (first < 0) return;
                if (first == 36) {
                    byte[] interleavedHeader = new byte[3];
                    if (!ReadExactly(source, interleavedHeader, 0, interleavedHeader.Length)) return;
                    int payloadLength = (interleavedHeader[1] << 8) | interleavedHeader[2];
                    byte[] payload = new byte[payloadLength];
                    if (!ReadExactly(source, payload, 0, payload.Length)) return;
                    destination.WriteByte((byte)first);
                    destination.Write(interleavedHeader, 0, interleavedHeader.Length);
                    if (payload.Length > 0) destination.Write(payload, 0, payload.Length);
                    destination.Flush();
                    continue;
                }

                List<byte> headerBytes = new List<byte>(1024);
                headerBytes.Add((byte)first);
                while (!EndsWithHeaderTerminator(headerBytes)) {
                    int next = source.ReadByte();
                    if (next < 0) return;
                    headerBytes.Add((byte)next);
                    if (headerBytes.Count > 65536) throw new IOException("RTSP response header exceeded 64 KiB.");
                }

                string header = Encoding.ASCII.GetString(headerBytes.ToArray());
                Match contentLengthMatch = Regex.Match(header, @"(?im)^Content-Length:[ \t]*(\d+)[ \t]*\r?$");
                int bodyLength = contentLengthMatch.Success ? Int32.Parse(contentLengthMatch.Groups[1].Value) : 0;
                if (bodyLength < 0 || bodyLength > 1048576) throw new IOException("RTSP response body size is invalid.");
                byte[] bodyBytes = new byte[bodyLength];
                if (!ReadExactly(source, bodyBytes, 0, bodyBytes.Length)) return;

                if (Regex.IsMatch(header, @"(?im)^Content-Type:[ \t]*application/sdp(?:[ \t]*;[^\r\n]*)?[ \t]*\r?$")) {
                    string sdp = Encoding.ASCII.GetString(bodyBytes);
                    string[] sdpLines = sdp.Replace("\r\n", "\n").Replace("\r", "\n").Split(new char[] { '\n' });
                    bool changed = false;
                    for (int lineIndex = 0; lineIndex < sdpLines.Length; lineIndex++) {
                        if (sdpLines[lineIndex].StartsWith("s=", StringComparison.Ordinal) &&
                            String.IsNullOrWhiteSpace(sdpLines[lineIndex].Substring(2))) {
                            sdpLines[lineIndex] = "s=SnapdragonWebcamLab";
                            changed = true;
                        }
                    }
                    string normalized = String.Join("\r\n", sdpLines);
                    if (changed) {
                        bodyBytes = Encoding.ASCII.GetBytes(normalized);
                        header = new Regex(@"(?im)^Content-Length:[^\r\n]*").Replace(
                            header, "Content-Length: " + bodyBytes.Length, 1);
                    }
                }

                byte[] outputHeader = Encoding.ASCII.GetBytes(header);
                destination.Write(outputHeader, 0, outputHeader.Length);
                if (bodyBytes.Length > 0) destination.Write(bodyBytes, 0, bodyBytes.Length);
                destination.Flush();
            }
        }

        public void Dispose() {
            stopping = true;
            try { listener.Stop(); } catch { }
        }
    }
}
'@
    }

    $proxy = [SnapdragonRtsp.SdpNormalizationProxy]::new($BindAddress, $ListenPort, $BindAddress, $UpstreamPort)
    $proxy.Start()
    return $proxy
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
$inputUrl = if ($InputTransport -eq 'srt') {
    "srt://${PcAddress}:${InputPort}?mode=caller&latency=${latencyMicroseconds}&payload_size=1316&transtype=live&messageapi=1"
} else {
    "rtsp://${PcAddress}:${RtspProxyPort}/spike"
}
$outputUrl = "srt://${PcAddress}:${OutputPort}?mode=caller&latency=${latencyMicroseconds}&payload_size=1316&transtype=live&messageapi=1"
$receiverUrl = "srt://${PcAddress}:${OutputPort}?mode=listener&latency=${latencyMicroseconds}&payload_size=1316&transtype=live&messageapi=1"
$receiver = $null
$agent = $null
$mediaProcess = $null
$sdpProxy = $null
$frameReader = $null
$activityStarted = $false
$frameSamples = @()
$clockCalibrationStart = $null
$clockCalibrationEnd = $null

try {
    Write-Host "Synthetic-only latency measurement; no webcam, audio, screen capture, or media file. Logs: $testDirectory"
    Write-Host "Input transport: $InputTransport; target ${Width}x${Height}@${Fps}, bitrate ${VideoBitrateKbps} kb/s; SRT return latency: ${LatencyMilliseconds} ms; window ${DurationSeconds} s."

    $receiverInfo = [System.Diagnostics.ProcessStartInfo]::new()
    $receiverInfo.FileName = $FfmpegPath
    $receiverInfo.UseShellExecute = $false
    $receiverInfo.CreateNoWindow = $true
    $receiverInfo.RedirectStandardOutput = $true
    $receiverInfo.RedirectStandardError = $true
    $receiverArguments = @(
        '-hide_banner', '-nostats', '-loglevel', 'info', '-fflags', '+nobuffer', '-flags', 'low_delay',
        '-i', $receiverUrl,
        '-vf', 'crop=264:32:32:96,format=gray,showinfo',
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
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $agentScript, '-Mode', 'synthetic',
        '-Width', "$Width", '-Height', "$Height", '-Fps', "$Fps", '-VideoBitrateKbps', "$VideoBitrateKbps"
    )
    if ($InputTransport -eq 'srt') {
        $agentArguments += @(
            '-TransportMode', 'listener', '-BindAddress', $PcAddress, '-Port', "$InputPort",
            '-LatencyMilliseconds', "$LatencyMilliseconds"
        )
    } else {
        $mediaMtxVersion = '1.22.1'
        $mediaMtxSha256 = '6E089BAB90E6BC95AC1493665935C27C6F0C317DF085785F14ED704C366B80A2'
        $runtimeRoot = Join-Path $env:LOCALAPPDATA "SnapdragonWebcamLab\spikes\mediamtx-$mediaMtxVersion"
        if (-not $MediaMtxPath) {
            $bundleRoot = Join-Path $runtimeRoot 'bundle'
            $zipName = "mediamtx_v${mediaMtxVersion}_windows_amd64.zip"
            $zipPath = Join-Path $runtimeRoot $zipName
            New-Item -ItemType Directory -Force -Path $runtimeRoot | Out-Null
            if (-not (Test-Path -LiteralPath $zipPath -PathType Leaf)) {
                Invoke-WebRequest -Uri "https://github.com/bluenviron/mediamtx/releases/download/v$mediaMtxVersion/$zipName" `
                    -OutFile $zipPath -UseBasicParsing
            }
            $actualHash = (Get-Sha256Hex $zipPath).ToUpperInvariant()
            if ($actualHash -ne $mediaMtxSha256) { throw "MediaMTX SHA-256 mismatch: $actualHash" }
            $MediaMtxPath = Join-Path $bundleRoot 'mediamtx.exe'
            if (-not (Test-Path -LiteralPath $MediaMtxPath -PathType Leaf)) {
                New-Item -ItemType Directory -Force -Path $bundleRoot | Out-Null
                Expand-Archive -LiteralPath $zipPath -DestinationPath $bundleRoot -Force
            }
        }
        if (-not (Test-Path -LiteralPath $MediaMtxPath -PathType Leaf)) { throw "MediaMTX not found: $MediaMtxPath" }
        if (-not (Test-TcpPortAvailable $PcAddress $RtspPort)) { throw "RTSP port ${PcAddress}:$RtspPort is already in use." }
        if (-not (Test-TcpPortAvailable $PcAddress $RtspProxyPort)) { throw "RTSP proxy port ${PcAddress}:$RtspProxyPort is already in use." }

        $mediaConfigPath = Join-Path $testDirectory 'mediamtx-rtsp.yml'
        $mediaConfig = @"
logLevel: debug
logDestinations: [stdout]
api: no
metrics: no
pprof: no
playback: no
rtsp: yes
rtspAddress: ${PcAddress}:$RtspPort
rtspTransports: [tcp]
rtmp: no
hls: no
webrtc: no
moq: no
srt: yes
srtAddress: 127.0.0.1:$InputPort
srtMinLatency: ${LatencyMilliseconds}ms
paths:
  spike:
    source: publisher
    overridePublisher: yes
"@
        [System.IO.File]::WriteAllText($mediaConfigPath, $mediaConfig, [System.Text.UTF8Encoding]::new($false))
        $validation = @(& $MediaMtxPath "--validate-conf=$mediaConfigPath" 2>&1 | ForEach-Object { $_.ToString() })
        if ($LASTEXITCODE -ne 0) { throw "MediaMTX config rejected: $($validation -join ' ')" }
        $mediaStdout = Join-Path $testDirectory 'mediamtx.stdout.log'
        $mediaStderr = Join-Path $testDirectory 'mediamtx.stderr.log'
        $mediaProcess = Start-Process -FilePath $MediaMtxPath -ArgumentList ('"' + $mediaConfigPath + '"') `
            -WorkingDirectory $testDirectory -WindowStyle Hidden -PassThru `
            -RedirectStandardOutput $mediaStdout -RedirectStandardError $mediaStderr
        Wait-TcpListener $PcAddress $RtspPort $mediaProcess
        $sdpProxy = Start-RtspSdpNormalizationProxy -BindAddress $PcAddress -ListenPort $RtspProxyPort -UpstreamPort $RtspPort
        $agentArguments += @(
            '-TransportMode', 'caller', '-SrtServerAddress', '127.0.0.1', '-Port', "$InputPort",
            '-SrtStreamId', 'publish:spike', '-LatencyMilliseconds', "$LatencyMilliseconds",
            '-ReconnectAttempts', '0', '-DisableDiscovery'
        )
        Write-Host "RTSP/RTP over TCP input: $inputUrl; local proxy only fills the empty SDP s= field and forwards media unchanged."
    }
    $agentArguments += @('-RunDurationSeconds', "$($DurationSeconds + 60)", '-TraceFrames')
    $agent = Start-Process -FilePath (Get-Command powershell.exe -ErrorAction Stop).Source `
        -ArgumentList $agentArguments -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput $agentStdout -RedirectStandardError $agentStderr
    if ($InputTransport -eq 'rtsp') {
        $publisherDeadline = (Get-Date).AddSeconds(15)
        $mediaStdout = Join-Path $testDirectory 'mediamtx.stdout.log'
        while ((Get-Date) -lt $publisherDeadline) {
            if ($agent.HasExited) { throw "Synthetic publisher exited before MediaMTX came online; inspect $agentStderr" }
            if ((Test-Path -LiteralPath $mediaStdout) -and
                (Get-Content -LiteralPath $mediaStdout -Raw) -match 'stream is available and online') { break }
            Start-Sleep -Milliseconds 200
        }
        if ((Get-Content -LiteralPath $mediaStdout -Raw) -notmatch 'stream is available and online') {
            throw 'Synthetic H.264 publisher did not become available in MediaMTX within 15 seconds.'
        }
        Write-Host 'MediaMTX reports that the synthetic H.264 path is online.'
    } else {
        Start-Sleep -Milliseconds 700
    }
    $agent.Refresh()
    if ($agent.HasExited) { throw "Synthetic source exited early; inspect $agentStderr" }

    $clockCalibrationStart = Get-AndroidPcClockCalibration -Serial $Serial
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
    $returnPtsByOrdinal = [System.Collections.Generic.Dictionary[int, object]]::new()
    foreach ($match in [regex]::Matches($receiverStderr, 'showinfo_\d+ @ .*?\bn:\s*(\d+)\s+pts:\s*(-?\d+)\s+pts_time:\s*(-?(?:\d+(?:\.\d*)?|\.\d+))')) {
        $ordinal = [int]$match.Groups[1].Value
        if (-not $returnPtsByOrdinal.ContainsKey($ordinal)) {
            $returnPtsByOrdinal[$ordinal] = [pscustomobject]@{
                Pts = [long]$match.Groups[2].Value
                PtsTimeSeconds = [double]::Parse($match.Groups[3].Value, [System.Globalization.CultureInfo]::InvariantCulture)
            }
        }
    }
    $receiverVideoMetadata = @($receiverStderr -split "`r?`n" | Where-Object { $_ -match 'Stream #0:\d+.*?Video:' } | Select-Object -First 1)
    if ($receiverVideoMetadata.Count) { Write-Host "Return stream metadata: $($receiverVideoMetadata[0].Trim())" }
    if (-not $agent.HasExited) {
        Stop-Process -Id $agent.Id -Force -ErrorAction SilentlyContinue
        [void]$agent.WaitForExit(5000)
    }
    $phoneLog = Invoke-Adb @('shell', 'run-as', $packageName, 'cat', 'files/srt_diagnostics.log')
    $clockCalibrationEnd = Get-AndroidPcClockCalibration -Serial $Serial
    Set-Content -LiteralPath $phoneLogPath -Value $phoneLog -Encoding UTF8
    $agentLog = if (Test-Path -LiteralPath $agentStdout) { Get-Content -LiteralPath $agentStdout -Raw } else { '' }

    $sourceEvents = [System.Collections.Generic.Dictionary[int, System.Collections.Generic.List[long]]]::new()
    $sourceFrameTimestampRecords = [System.Collections.Generic.List[object]]::new()
    foreach ($match in [regex]::Matches($agentLog, 'source_frame_qpc=(\d+)\s+frame_id=(\d+)')) {
        $id = [int]$match.Groups[2].Value
        if (-not $sourceEvents.ContainsKey($id)) { $sourceEvents[$id] = [System.Collections.Generic.List[long]]::new() }
        $sourceEvents[$id].Add([long]$match.Groups[1].Value)
    }
    foreach ($match in [regex]::Matches($agentLog, 'source_frame_qpc=(\d+)\s+frame_id=(\d+).*?\bpts:\s*(-?\d+)\s+pts_time:\s*(-?(?:\d+(?:\.\d*)?|\.\d+))')) {
        $sourcePtsTimeSeconds = $match.Groups[4].Value
        $sourcePtsTimeUs = [long][Math]::Round(
            [double]::Parse($sourcePtsTimeSeconds, [System.Globalization.CultureInfo]::InvariantCulture) * 1000000.0)
        $sourceFrameTimestampRecords.Add([pscustomobject]@{
            FrameId = [int]$match.Groups[2].Value
            SourceQpc = [long]$match.Groups[1].Value
            SourcePts = [long]$match.Groups[3].Value
            SourcePtsTimeUs = $sourcePtsTimeUs
            SourcePtsTimeSeconds = $sourcePtsTimeSeconds
        })
    }
    if ($sourceFrameTimestampRecords.Count) {
        $sourceFrameTimestampRecords | Export-Csv -NoTypeInformation -Delimiter ';' -Encoding UTF8 (Join-Path $testDirectory 'source_frame_timestamps.csv')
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
        $latencyRecords.Add([pscustomobject]@{ FrameOrdinal = $sample.FrameOrdinal; FrameId = $sample.FrameId; ReturnQpc = $sample.ReturnQpc; AgeMs = $ageMs })
        [void]$seenFrames.Add([string]$sample.FrameId)
    }
    Add-FrameDelayVariation -Records $latencyRecords.ToArray()
    $returnFrameTimestampRecords = foreach ($sample in $frameSamples) {
        $returnPts = if ($returnPtsByOrdinal.ContainsKey([int]$sample.FrameOrdinal)) {
            $returnPtsByOrdinal[[int]$sample.FrameOrdinal]
        } else { $null }
        [pscustomobject]@{
            FrameOrdinal = $sample.FrameOrdinal
            FrameId = $sample.FrameId
            ReturnQpc = $sample.ReturnQpc
            ReturnPts = if ($null -ne $returnPts) { $returnPts.Pts } else { '' }
            ReturnPtsTimeSeconds = if ($null -ne $returnPts) { $returnPts.PtsTimeSeconds.ToString('F6', [System.Globalization.CultureInfo]::InvariantCulture) } else { '' }
        }
    }
    if ($returnFrameTimestampRecords.Count) {
        $returnFrameTimestampRecords | Export-Csv -NoTypeInformation -Delimiter ';' -Encoding UTF8 (Join-Path $testDirectory 'return_frame_timestamps.csv')
    }
    $playerMetadataMatches = [regex]::Matches($phoneLog, '(?m)^(?<epoch>\d+)\s+player_video_frame_metadata\s+(?<fields>.*)$')
    $playerFrameStageRecords = [System.Collections.Generic.List[object]]::new()
    $clockMapping = Get-AndroidPcClockMapping -StartCalibration $clockCalibrationStart -EndCalibration $clockCalibrationEnd
    $sourceFramesByPtsUs = [System.Collections.Generic.Dictionary[long, System.Collections.Generic.List[object]]]::new()
    foreach ($sourceRecord in $sourceFrameTimestampRecords) {
        if (-not $sourceFramesByPtsUs.ContainsKey([long]$sourceRecord.SourcePtsTimeUs)) {
            $sourceFramesByPtsUs[[long]$sourceRecord.SourcePtsTimeUs] = [System.Collections.Generic.List[object]]::new()
        }
        $sourceFramesByPtsUs[[long]$sourceRecord.SourcePtsTimeUs].Add($sourceRecord)
    }
    $returnFramesById = [System.Collections.Generic.Dictionary[int, System.Collections.Generic.List[object]]]::new()
    foreach ($returnRecord in $returnFrameTimestampRecords) {
        if (-not $returnFramesById.ContainsKey([int]$returnRecord.FrameId)) {
            $returnFramesById[[int]$returnRecord.FrameId] = [System.Collections.Generic.List[object]]::new()
        }
        $returnFramesById[[int]$returnRecord.FrameId].Add($returnRecord)
    }
    foreach ($metadataMatch in $playerMetadataMatches) {
        $fields = @{}
        foreach ($fieldMatch in [regex]::Matches($metadataMatch.Groups['fields'].Value, '(?<key>[A-Za-z0-9_]+)=(?<value>[^\s]+)')) {
            $fields[$fieldMatch.Groups['key'].Value] = $fieldMatch.Groups['value'].Value
        }
        if (-not $clockMapping.IsValid -or -not $fields.ContainsKey('presentation_time_us') -or
            -not $fields.ContainsKey('callback_nano_time_ns') -or -not $fields.ContainsKey('release_time_ns')) { continue }
        $presentationTimeUs = [long]$fields['presentation_time_us']
        $matchingSourcePtsUs = $presentationTimeUs
        $ptsMatchDeltaUs = 0L
        if (-not $sourceFramesByPtsUs.ContainsKey($presentationTimeUs)) {
            $closest = $sourceFramesByPtsUs.Keys | ForEach-Object {
                [pscustomobject]@{ PtsUs = [long]$_; DeltaUs = [Math]::Abs([long]$_ - $presentationTimeUs) }
            } | Sort-Object DeltaUs | Select-Object -First 1
            if ($null -eq $closest -or $closest.DeltaUs -gt 1000) { continue }
            $matchingSourcePtsUs = [long]$closest.PtsUs
            $ptsMatchDeltaUs = [long]$closest.DeltaUs
        }
        $matchingSourceRecord = $sourceFramesByPtsUs[$matchingSourcePtsUs][0]
        if (-not $returnFramesById.ContainsKey([int]$matchingSourceRecord.FrameId)) { continue }
        $eventEpochMs = [double]::Parse($metadataMatch.Groups['epoch'].Value, [System.Globalization.CultureInfo]::InvariantCulture)
        $callbackPcQpc = [double]$clockCalibrationStart.PcQpc +
            (($eventEpochMs - [double]$clockCalibrationStart.AndroidEpochMs) * [double]$clockMapping.QpcPerAndroidMs)
        $returnRecord = @($returnFramesById[[int]$matchingSourceRecord.FrameId] | Sort-Object {
            [Math]::Abs([double]$_.ReturnQpc - $callbackPcQpc)
        } | Select-Object -First 1)[0]
        $sourceQpc = [double]$matchingSourceRecord.SourceQpc
        $returnQpc = [double]$returnRecord.ReturnQpc
        $callbackToReturnMs = ($returnQpc - $callbackPcQpc) * 1000.0 / [System.Diagnostics.Stopwatch]::Frequency
        $sourceToCallbackMs = ($callbackPcQpc - $sourceQpc) * 1000.0 / [System.Diagnostics.Stopwatch]::Frequency
        $releaseTimeNs = [long]$fields['release_time_ns']
        $callbackNanoTimeNs = [long]$fields['callback_nano_time_ns']
        $releasePcQpc = $null
        $sourceToReleaseMs = $null
        $releaseToReturnMs = $null
        if ($releaseTimeNs -ne [long]::MinValue -and $releaseTimeNs -ne ([long]::MinValue + 1)) {
            $releaseEpochMs = $eventEpochMs + (($releaseTimeNs - $callbackNanoTimeNs) / 1000000.0)
            $releasePcQpc = [double]$clockCalibrationStart.PcQpc +
                (($releaseEpochMs - [double]$clockCalibrationStart.AndroidEpochMs) * [double]$clockMapping.QpcPerAndroidMs)
            $sourceToReleaseMs = ($releasePcQpc - $sourceQpc) * 1000.0 / [System.Diagnostics.Stopwatch]::Frequency
            $releaseToReturnMs = ($returnQpc - $releasePcQpc) * 1000.0 / [System.Diagnostics.Stopwatch]::Frequency
        }
        $playerFrameStageRecords.Add([pscustomobject]@{
            PresentationTimeUs = $presentationTimeUs
            SourcePtsTimeUs = $matchingSourcePtsUs
            ReturnPtsTimeUs = if ($returnRecord.ReturnPtsTimeSeconds) {
                [long][Math]::Round([double]::Parse([string]$returnRecord.ReturnPtsTimeSeconds, [System.Globalization.CultureInfo]::InvariantCulture) * 1000000.0)
            } else { '' }
            PtsMatchDeltaUs = $ptsMatchDeltaUs
            FrameId = $returnRecord.FrameId
            SourcePtsTimeSeconds = $matchingSourceRecord.SourcePtsTimeSeconds
            SourceQpc = [long]$sourceQpc
            CallbackEpochMs = $eventEpochMs
            CallbackPcQpc = [long]$callbackPcQpc
            ReleaseTimeNs = $releaseTimeNs
            CallbackNanoTimeNs = $callbackNanoTimeNs
            SourceToCallbackMs = [Math]::Round($sourceToCallbackMs, 3)
            CallbackToReturnMs = [Math]::Round($callbackToReturnMs, 3)
            SourceToReleaseMs = if ($null -ne $sourceToReleaseMs) { [Math]::Round($sourceToReleaseMs, 3) } else { '' }
            ReleaseToReturnMs = if ($null -ne $releaseToReturnMs) { [Math]::Round($releaseToReturnMs, 3) } else { '' }
            EndToEndMs = [Math]::Round(($returnQpc - $sourceQpc) * 1000.0 / [System.Diagnostics.Stopwatch]::Frequency, 3)
            PlayerSpeed = if ($fields.ContainsKey('speed')) { $fields['speed'] } else { '' }
            PlayerBufferedDurationMs = if ($fields.ContainsKey('player_buffered_duration_ms')) { [long]$fields['player_buffered_duration_ms'] } else { '' }
            PlayerBufferSampleAgeMs = if ($fields.ContainsKey('player_buffer_sample_age_ms')) { [long]$fields['player_buffer_sample_age_ms'] } else { '' }
            LoadControlBufferedMs = if ($fields.ContainsKey('load_control_buffered_ms')) { [long]$fields['load_control_buffered_ms'] } else { '' }
            LoadControlContinue = if ($fields.ContainsKey('load_control_continue')) { $fields['load_control_continue'] } else { '' }
        })
    }
    if ($playerFrameStageRecords.Count) {
        $playerFrameStageCsv = Join-Path $testDirectory 'player_frame_stage_latency.csv'
        $playerFrameStageRecords | Export-Csv -NoTypeInformation -Delimiter ';' -Encoding UTF8 $playerFrameStageCsv
        $sourceToCallback = [double[]]@($playerFrameStageRecords | ForEach-Object { [double]$_.SourceToCallbackMs })
        $callbackToReturn = [double[]]@($playerFrameStageRecords | ForEach-Object { [double]$_.CallbackToReturnMs })
        Write-Host ("Source-PTS and return-marker matched callbacks: {0}/{1}; source→player callback p50/p95={2:F1}/{3:F1} ms; callback→PC return p50/p95={4:F1}/{5:F1} ms; stage CSV: {6}" -f `
            $playerFrameStageRecords.Count, $playerMetadataMatches.Count,
            (Get-Percentile $sourceToCallback 0.50), (Get-Percentile $sourceToCallback 0.95),
            (Get-Percentile $callbackToReturn 0.50), (Get-Percentile $callbackToReturn 0.95), $playerFrameStageCsv)
        $freshBufferRows = @($playerFrameStageRecords | Where-Object {
            -not [string]::IsNullOrWhiteSpace([string]$_.PlayerBufferedDurationMs) -and
            -not [string]::IsNullOrWhiteSpace([string]$_.PlayerBufferSampleAgeMs) -and
            -not [string]::IsNullOrWhiteSpace([string]$_.LoadControlBufferedMs) -and
            $_.PlayerBufferSampleAgeMs -ge 0 -and $_.PlayerBufferSampleAgeMs -le 1500
        })
        if ($freshBufferRows.Count) {
            $bufferMs = [double[]]@($freshBufferRows | ForEach-Object { [double]$_.PlayerBufferedDurationMs })
            $bufferAgeMs = [double[]]@($freshBufferRows | ForEach-Object { [double]$_.PlayerBufferSampleAgeMs })
            $loadBufferMs = [double[]]@($freshBufferRows | ForEach-Object { [double]$_.LoadControlBufferedMs })
            Write-Host ("Fresh player-buffer snapshots at callbacks: n={0}; total buffer p50/p95={1:F1}/{2:F1} ms; LoadControl p50/p95={3:F1}/{4:F1} ms; snapshot age p50/p95={5:F0}/{6:F0} ms" -f `
                $freshBufferRows.Count, (Get-Percentile $bufferMs 0.50), (Get-Percentile $bufferMs 0.95),
                (Get-Percentile $loadBufferMs 0.50), (Get-Percentile $loadBufferMs 0.95),
                (Get-Percentile $bufferAgeMs 0.50), (Get-Percentile $bufferAgeMs 0.95))
        } else {
            Write-Warning 'No fresh player-buffer snapshots could be paired with the metadata callbacks.'
        }
    } else {
        Write-Warning "No player metadata callbacks matched both source PTS and returned marker IDs. Player callbacks=$($playerMetadataMatches.Count); source PTS=$($sourceFramesByPtsUs.Count); returned marker IDs=$($returnFramesById.Count). Stage attribution is inconclusive."
    }

    $playerBuffers = [System.Collections.Generic.List[int]]::new()
    $loadControlBuffers = [System.Collections.Generic.List[int]]::new()
    foreach ($match in [regex]::Matches($phoneLog, 'player_buffered_duration_ms=(\d+) load_control_buffered_ms=(\d+)')) {
        $playerBuffers.Add([int]$match.Groups[1].Value)
        $loadControlBuffers.Add([int]$match.Groups[2].Value)
    }
    $srtDiagnosticSamples = @(Get-SrtDiagnosticSamples -DiagnosticLog $phoneLog)
    [void](Write-AndroidPcClockCorrelation `
        -DiagnosticLog $phoneLog `
        -StartCalibration $clockCalibrationStart `
        -EndCalibration $clockCalibrationEnd `
        -AgeRecords $latencyRecords.ToArray() `
        -CsvPath (Join-Path $testDirectory 'android_pc_clock_correlation.csv') `
        -NearbyWindowSeconds 1.0)
    Write-SrtDiagnosticSummary -Samples $srtDiagnosticSamples -CsvPath (Join-Path $testDirectory 'srt_link_samples.csv')
    $playerFrameMetadataCount = [regex]::Matches($phoneLog, '(?m)^\d+\s+player_video_frame_metadata\s+').Count
    Write-Host "Frame PTS traces: player callbacks=$playerFrameMetadataCount; return frames with FFmpeg PTS=$($returnPtsByOrdinal.Count); source frames with QPC/PTS=$($sourceFrameTimestampRecords.Count)."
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
                FrameOrdinal = $record.FrameOrdinal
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
    try {
        $failurePhoneLog = Invoke-Adb @('shell', 'run-as', $packageName, 'cat', 'files/srt_diagnostics.log')
        Set-Content -LiteralPath $phoneLogPath -Value $failurePhoneLog -Encoding UTF8
    } catch { }
    try {
        $filteredAndroidLog = Invoke-Adb @('logcat', '-d', '-s', 'SnapdragonWebcam:E', 'ExoPlayerImplInternal:E', 'RtspMediaPeriod:E', 'RtspMediaSource:E', 'RtspClient:E')
        Set-Content -LiteralPath (Join-Path $testDirectory 'android-media-errors.log') -Value $filteredAndroidLog -Encoding UTF8
    } catch { }
    if ($agent -and -not $agent.HasExited) { Stop-ProcessTree $agent }
    if ($receiver -and -not $receiver.HasExited) { Stop-ProcessTree $receiver }
    if ($sdpProxy) { $sdpProxy.Dispose() }
    if ($mediaProcess -and -not $mediaProcess.HasExited) { Stop-ProcessTree $mediaProcess }
    if ($frameReader) { $frameReader.Stop() }
}
