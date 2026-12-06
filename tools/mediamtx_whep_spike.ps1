[CmdletBinding()]
param(
    [string]$FfmpegPath,
    [string]$MediaMtxPath,
    [string]$PcAddress = '127.0.0.1',
    [string]$CameraDeviceId,
    [ValidateRange(160, 3840)]
    [int]$Width = 1280,
    [ValidateRange(120, 2160)]
    [int]$Height = 720,
    [ValidateRange(1, 60)]
    [int]$Fps = 30,
    [ValidateRange(0, 3600)]
    [int]$RunDurationSeconds = 60,
    [ValidateSet('libx264', 'h264_amf', 'h264_mf')]
    [string]$VideoEncoder = 'libx264'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

function Test-PrivateIPv4([string]$Address) {
    $parsed = $null
    if (-not [System.Net.IPAddress]::TryParse($Address, [ref]$parsed) -or
        $parsed.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) { return $false }
    $octets = $Address.Split('.') | ForEach-Object { [int]$_ }
    return $octets[0] -eq 127 -or $octets[0] -eq 10 -or
        ($octets[0] -eq 172 -and $octets[1] -ge 16 -and $octets[1] -le 31) -or
        ($octets[0] -eq 192 -and $octets[1] -eq 168)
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
        if ($Process.HasExited) { throw "MediaMTX encerrou na inicialização (exit $($Process.ExitCode))." }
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
    throw "MediaMTX não abriu o endpoint HTTP WebRTC em ${Address}:$Port."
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

if (-not (Test-PrivateIPv4 $PcAddress)) {
    throw 'PcAddress deve ser 127.0.0.1 ou um IPv4 privado da LAN; nenhum serviço público será aberto.'
}

$agentPath = Join-Path $PSScriptRoot 'pc_agent.ps1'
if (-not (Test-Path -LiteralPath $agentPath -PathType Leaf)) { throw "Agente PC não encontrado: $agentPath" }

$mediaMtxVersion = '1.22.1'
$mediaMtxZipName = "mediamtx_v${mediaMtxVersion}_windows_amd64.zip"
$mediaMtxSha256 = '6E089BAB90E6BC95AC1493665935C27C6F0C317DF085785F14ED704C366B80A2'
$runtimeRoot = Join-Path $env:LOCALAPPDATA "SnapdragonWebcamLab\spikes\mediamtx-$mediaMtxVersion"
$bundleRoot = Join-Path $runtimeRoot 'bundle'
$zipPath = Join-Path $runtimeRoot $mediaMtxZipName

if (-not $MediaMtxPath) {
    New-Item -ItemType Directory -Force -Path $runtimeRoot | Out-Null
    $releaseUrl = "https://github.com/bluenviron/mediamtx/releases/download/v$mediaMtxVersion/$mediaMtxZipName"
    if (-not (Test-Path -LiteralPath $zipPath -PathType Leaf)) {
        Write-Host "Baixando MediaMTX v$mediaMtxVersion do release oficial..."
        Invoke-WebRequest -Uri $releaseUrl -OutFile $zipPath -UseBasicParsing
    }
    $actualHash = (Get-Sha256Hex $zipPath).ToUpperInvariant()
    if ($actualHash -ne $mediaMtxSha256) {
        throw "SHA-256 inválido para MediaMTX: esperado $mediaMtxSha256, recebido $actualHash."
    }
    $MediaMtxPath = Join-Path $bundleRoot 'mediamtx.exe'
    if (-not (Test-Path -LiteralPath $MediaMtxPath -PathType Leaf)) {
        New-Item -ItemType Directory -Force -Path $bundleRoot | Out-Null
        Expand-Archive -LiteralPath $zipPath -DestinationPath $bundleRoot -Force
    }
}
if (-not (Test-Path -LiteralPath $MediaMtxPath -PathType Leaf)) {
    throw "MediaMTX não encontrado: $MediaMtxPath"
}

$runId = Get-Date -Format 'yyyyMMdd_HHmmss'
$runRoot = Join-Path $runtimeRoot "runs\$runId"
New-Item -ItemType Directory -Force -Path $runRoot | Out-Null
$configPath = Join-Path $runRoot 'mediamtx.yml'
$stdoutPath = Join-Path $runRoot 'mediamtx.stdout.log'
$stderrPath = Join-Path $runRoot 'mediamtx.stderr.log'
$config = @"
logLevel: info
logDestinations: [stdout]
api: no
metrics: no
pprof: no
playback: no
rtsp: no
rtmp: no
hls: no
moq: no
webrtc: yes
webrtcAddress: ${PcAddress}:8889
webrtcLocalUDPAddress: ${PcAddress}:8189
webrtcLocalTCPAddress: ''
webrtcIPsFromInterfaces: no
webrtcAdditionalHosts: ['${PcAddress}']
webrtcICEServers2: []
srt: yes
srtAddress: 127.0.0.1:8890
srtMinLatency: 30ms
paths:
  spike:
    source: publisher
    overridePublisher: yes
"@
[System.IO.File]::WriteAllText($configPath, $config, [System.Text.UTF8Encoding]::new($false))
$validationOutput = @(& $MediaMtxPath "--validate-conf=$configPath" 2>&1 | ForEach-Object { $_.ToString() })
$validationExitCode = $LASTEXITCODE
if ($validationExitCode -ne 0) {
    throw "Configuração MediaMTX inválida: $($validationOutput -join ' ')"
}

foreach ($port in @(8889)) {
    if (-not (Test-TcpPortAvailable $PcAddress $port)) {
        throw "A porta TCP ${PcAddress}:$port já está ocupada. O script não encerrou processos existentes."
    }
}

$mediaProcess = $null
try {
    $mediaArgs = '"' + $configPath + '"'
    $mediaProcess = Start-Process -FilePath $MediaMtxPath -ArgumentList $mediaArgs `
        -WorkingDirectory $runRoot -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput $stdoutPath -RedirectStandardError $stderrPath
    Wait-TcpListener $PcAddress 8889 $mediaProcess

    $whepUrl = "http://${PcAddress}:8889/spike/whep"
    Write-Host "MediaMTX v$mediaMtxVersion ativo; somente caminho 'spike' habilitado."
    Write-Host "WHEP para o teste Android/browser: $whepUrl"
    Write-Host "Publicação SRT restrita ao loopback: 127.0.0.1:8890, streamid=publish:spike."
    Write-Host "Logs e configuração locais: $runRoot"
    Write-Host 'A S600L permanece conectada somente ao PC. Nenhum arquivo de mídia será salvo.'

    $mode = if ($CameraDeviceId) { 'camera' } else { 'synthetic' }
    $agentArgs = @(
        '-NoProfile', '-File', $agentPath,
        '-Mode', $mode,
        '-TransportMode', 'caller',
        '-SrtServerAddress', '127.0.0.1',
        '-Port', '8890',
        '-SrtStreamId', 'publish:spike',
        '-Width', "$Width", '-Height', "$Height", '-Fps', "$Fps",
        '-VideoEncoder', $VideoEncoder,
        '-LatencyMilliseconds', '30',
        '-RunDurationSeconds', "$RunDurationSeconds",
        '-ReconnectAttempts', '0',
        '-DisableDiscovery'
    )
    if ($CameraDeviceId) { $agentArgs += @('-DeviceId', $CameraDeviceId) }
    if ($FfmpegPath) { $agentArgs += @('-FfmpegPath', $FfmpegPath) }
    & powershell.exe @agentArgs
    $agentExitCode = $LASTEXITCODE
    if ($agentExitCode -ne 0) { throw "O agente FFmpeg encerrou com exit code $agentExitCode." }
} finally {
    if ($mediaProcess -and -not $mediaProcess.HasExited) {
        Stop-Process -Id $mediaProcess.Id -Force
        $mediaProcess.WaitForExit(5000) | Out-Null
    }
}
