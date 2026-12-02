[CmdletBinding()]
param(
    [ValidateSet('listener', 'caller')]
    [string]$Mode = 'listener',
    [string]$FfmpegPath,
    [string]$BindAddress,
    [string]$DestinationAddress,
    [ValidateRange(1, 65535)]
    [int]$Port = 9998,
    [ValidateRange(160, 3840)]
    [int]$Width = 1280,
    [ValidateRange(120, 2160)]
    [int]$Height = 720,
    [ValidateRange(1, 60)]
    [int]$Fps = 30,
    [ValidateRange(1, 5000)]
    [int]$LatencyMilliseconds = 120,
    [ValidateRange(0, 20)]
    [int]$MaxRestarts = 3,
    [ValidateRange(0, 3600)]
    [int]$RunDurationSeconds = 0
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if (-not $FfmpegPath) {
    $ffmpegCommand = Get-Command ffmpeg -ErrorAction SilentlyContinue
    if ($ffmpegCommand) {
        $FfmpegPath = $ffmpegCommand.Source
    }
}

if (-not $FfmpegPath -or -not (Test-Path -LiteralPath $FfmpegPath -PathType Leaf)) {
    throw 'FFmpeg was not found. Install FFmpeg or pass -FfmpegPath.'
}

$encoderOutput = (& $FfmpegPath -hide_banner -encoders 2>&1 | Out-String)
if ($encoderOutput -match '(?m)\blibopenh264\b') {
    $videoEncoder = 'libopenh264'
    $videoEncoderOptions = @()
} elseif ($encoderOutput -match '(?m)\blibx264\b') {
    $videoEncoder = 'libx264'
    $videoEncoderOptions = @('-preset', 'ultrafast', '-tune', 'zerolatency')
} else {
    throw 'FFmpeg needs libopenh264 or libx264 for H.264 encoding.'
}

$protocolOutput = (& $FfmpegPath -hide_banner -protocols 2>&1 | Out-String)
if ($protocolOutput -notmatch '(?m)^\s*srt\s*$') {
    throw 'This FFmpeg build does not include the SRT protocol.'
}
Write-Host "Using H.264 encoder: $videoEncoder"

function Test-LocalIPv4([string]$Address) {
    $parsed = $null
    if (-not [System.Net.IPAddress]::TryParse($Address, [ref]$parsed) -or
        $parsed.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
        return $false
    }

    $octets = $Address.Split('.') | ForEach-Object { [int]$_ }
    return $octets[0] -eq 127 -or
        $octets[0] -eq 10 -or
        ($octets[0] -eq 172 -and $octets[1] -ge 16 -and $octets[1] -le 31) -or
        ($octets[0] -eq 192 -and $octets[1] -eq 168)
}

if ($Mode -eq 'listener') {
    if (-not $BindAddress) {
        $candidates = @(
            Get-NetIPAddress -AddressFamily IPv4 -ErrorAction Stop |
                Where-Object { Test-LocalIPv4 $_.IPAddress } |
                Select-Object -ExpandProperty IPAddress -Unique
        )
        if ($candidates.Count -ne 1) {
            $found = if ($candidates.Count) { $candidates -join ', ' } else { 'none' }
            throw "Could not choose one local IPv4 address ($found). Pass -BindAddress explicitly."
        }
        $BindAddress = $candidates[0]
    }

    if (-not (Test-LocalIPv4 $BindAddress)) {
        throw 'BindAddress must be a loopback or RFC1918 IPv4 address.'
    }
    $latencyMicroseconds = $LatencyMilliseconds * 1000
    $endpoint = "srt://${BindAddress}:${Port}?mode=listener&latency=${latencyMicroseconds}&payload_size=1316&transtype=live&messageapi=1"
    Write-Host "Synthetic SRT listener: $endpoint"
    Write-Host "Enter this on the phone (SRT URL latency in microseconds): srt://${BindAddress}:${Port}?mode=caller&latency=${latencyMicroseconds}&payload_size=1316&transtype=live&messageapi=1"
} else {
    if (-not (Test-LocalIPv4 $DestinationAddress)) {
        throw 'For caller mode, DestinationAddress must be the phone RFC1918 IPv4 address.'
    }
    $latencyMicroseconds = $LatencyMilliseconds * 1000
    $endpoint = "srt://${DestinationAddress}:${Port}?mode=caller&latency=${latencyMicroseconds}&payload_size=1316&transtype=live&messageapi=1"
    Write-Host "Synthetic SRT caller: $endpoint"
    Write-Host 'Set the phone receiver to listener mode on the destination address and port.'
}

$filter = "drawtext=fontfile='C\:/Windows/Fonts/arial.ttf':text='NX809J M1 frame %{n}':fontcolor=white:fontsize=38:box=1:boxcolor=black@0.65:x=32:y=32"
Write-Host 'This script does not change Windows Firewall rules.'

$arguments = @(
    '-hide_banner',
    '-loglevel', 'info',
    '-re', '-f', 'lavfi', '-i', "testsrc2=size=${Width}x${Height}:rate=${Fps}",
    '-re', '-f', 'lavfi', '-i', 'sine=frequency=997:sample_rate=48000',
    '-vf', $filter,
    '-c:v', $videoEncoder
)
$arguments += $videoEncoderOptions
$arguments += @(
    '-b:v', '1800k',
    '-maxrate:v', '1800k',
    '-bufsize:v', '3600k',
    '-profile:v', 'main',
    '-g', "$Fps",
    '-bf', '0',
    '-pix_fmt', 'yuv420p',
    '-c:a', 'aac',
    '-b:a', '96k',
    '-ar', '48000',
    '-ac', '2',
    '-flush_packets', '1',
    '-f', 'mpegts',
    $endpoint
)
if ($RunDurationSeconds -gt 0) {
    $arguments = $arguments[0..($arguments.Count - 2)] + @('-t', "$RunDurationSeconds") + $arguments[-1]
}

for ($attempt = 0; ; $attempt++) {
    & $FfmpegPath @arguments
    $ffmpegExitCode = $LASTEXITCODE
    if ($ffmpegExitCode -eq 0 -or $attempt -ge $MaxRestarts) {
        exit $ffmpegExitCode
    }

    Write-Warning "FFmpeg listener exited with code $ffmpegExitCode; reopening SRT listener ($($attempt + 1)/$MaxRestarts). Press Ctrl+C to stop."
    Start-Sleep -Seconds 1
}
