[CmdletBinding()]
param(
    [ValidateSet('doctor', 'devices', 'formats', 'synthetic', 'camera')]
    [string]$Mode = 'doctor',
    [string]$FfmpegPath,
    [string]$PhoneAddress,
    [ValidateRange(1, 65535)]
    [int]$Port = 9998,
    [string]$DeviceName,
    [ValidateRange(160, 3840)]
    [int]$Width = 1280,
    [ValidateRange(120, 2160)]
    [int]$Height = 720,
    [ValidateRange(1, 60)]
    [int]$Fps = 30,
    [ValidateRange(0, 3600)]
    [int]$RunDurationSeconds = 0
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if (-not $FfmpegPath) {
    $ffmpegCommand = Get-Command ffmpeg -ErrorAction SilentlyContinue
    if ($ffmpegCommand) { $FfmpegPath = $ffmpegCommand.Source }
}
if (-not $FfmpegPath -or -not (Test-Path -LiteralPath $FfmpegPath -PathType Leaf)) {
    throw 'FFmpeg was not found. Install an FFmpeg build with SRT support or pass -FfmpegPath.'
}

function Invoke-FfmpegListing([string[]]$Arguments) {
    & $FfmpegPath @Arguments 2>&1 | ForEach-Object { $_.ToString() }
}

function Test-LocalIPv4([string]$Address) {
    $parsed = $null
    if (-not [System.Net.IPAddress]::TryParse($Address, [ref]$parsed) -or
        $parsed.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) { return $false }
    $octets = $Address.Split('.') | ForEach-Object { [int]$_ }
    return $octets[0] -eq 127 -or $octets[0] -eq 10 -or
        ($octets[0] -eq 172 -and $octets[1] -ge 16 -and $octets[1] -le 31) -or
        ($octets[0] -eq 192 -and $octets[1] -eq 168)
}

if ($Mode -eq 'devices') {
    Write-Host 'Dispositivos DirectShow disponíveis. A listagem não inicia captura.'
    Invoke-FfmpegListing @('-hide_banner', '-list_devices', 'true', '-f', 'dshow', '-i', 'dummy')
    exit 0
}

if ($Mode -eq 'formats') {
    if (-not $DeviceName) { throw 'Pass -DeviceName with the exact DirectShow display name.' }
    Write-Host "Formatos anunciados para: $DeviceName"
    Invoke-FfmpegListing @('-hide_banner', '-list_options', 'true', '-f', 'dshow', '-i', "video=$DeviceName")
    exit 0
}

$encoderListing = (Invoke-FfmpegListing @('-hide_banner', '-encoders') | Out-String)
$protocolListing = (Invoke-FfmpegListing @('-hide_banner', '-protocols') | Out-String)
if ($protocolListing -notmatch '(?m)^\s*srt\s*$') { throw 'This FFmpeg build does not include the SRT protocol.' }

if ($encoderListing -match '(?m)\blibx264\b') {
    $videoEncoder = 'libx264'
    $encoderOptions = @('-preset', 'ultrafast', '-tune', 'zerolatency')
} elseif ($encoderListing -match '(?m)\bh264_mf\b') {
    $videoEncoder = 'h264_mf'
    $encoderOptions = @('-scenario', 'live_streaming', '-rate_control', 'ld_vbr')
} else {
    throw 'FFmpeg needs libx264 or Media Foundation h264_mf for H.264 encoding.'
}

if ($Mode -eq 'doctor') {
    $version = (Invoke-FfmpegListing @('-hide_banner', '-version') | Select-Object -First 1)
    Write-Host "FFmpeg: $version"
    Write-Host "SRT: available; H.264 encoder: $videoEncoder"
    Write-Host 'Capture backend: DirectShow (dshow); use -Mode devices to enumerate without starting capture.'
    Write-Host 'Network policy: local IPv4 only; this agent never edits Windows Firewall rules.'
    exit 0
}

if (-not $PhoneAddress -or -not (Test-LocalIPv4 $PhoneAddress)) {
    throw 'Pass -PhoneAddress as the REDMAGIC private IPv4 address (or 127.0.0.1 for a local loopback check).'
}
if ($Mode -eq 'camera' -and -not $DeviceName) {
    throw 'Pass -DeviceName with the DirectShow name shown by -Mode devices.'
}

$arguments = @('-hide_banner', '-loglevel', 'info', '-fflags', '+nobuffer', '-flags', 'low_delay')
if ($Mode -eq 'synthetic') {
    $arguments += @('-re', '-f', 'lavfi', '-i', "testsrc2=size=${Width}x${Height}:rate=${Fps}")
    $filter = "drawtext=fontfile='C\:/Windows/Fonts/arial.ttf':text='NX809J frame %{n}':fontcolor=white:fontsize=36:box=1:boxcolor=black@0.65:x=32:y=32"
    $arguments += @('-vf', $filter)
    Write-Host "Fonte sintética ${Width}x${Height}@${Fps}; webcam não utilizada."
} else {
    $arguments += @('-f', 'dshow', '-video_size', "${Width}x${Height}", '-framerate', "$Fps", '-i', "video=$DeviceName")
    Write-Host "Captura DirectShow solicitada: $DeviceName · ${Width}x${Height}@${Fps}. Confirme o modo negociado no log FFmpeg."
}

$arguments += @('-an', '-c:v', $videoEncoder)
$arguments += $encoderOptions
$arguments += @(
    '-b:v', '1800k', '-maxrate:v', '1800k', '-bufsize:v', '3600k',
    '-profile:v', 'main', '-g', "$Fps", '-bf', '0', '-pix_fmt', 'yuv420p',
    '-flush_packets', '1', '-f', 'mpegts',
    "srt://${PhoneAddress}:${Port}?mode=caller&latency=120&payload_size=1316&transtype=live"
)
if ($RunDurationSeconds -gt 0) {
    $outputUrl = $arguments[-1]
    $arguments = $arguments[0..($arguments.Count - 2)] + @('-t', "$RunDurationSeconds", $outputUrl)
}

Write-Host "Enviando MPEG-TS/H.264 por SRT para ${PhoneAddress}:${Port} usando $videoEncoder."
Write-Host 'No áudio é enviado ao telefone; mantenha o áudio no PC/OBS conforme a arquitetura atual.'
Write-Host 'Este agente não altera o Firewall. Se a conexão for bloqueada, encerre e configure a regra local manualmente.'
& $FfmpegPath @arguments
exit $LASTEXITCODE
