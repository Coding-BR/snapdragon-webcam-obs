[CmdletBinding()]
param(
    [ValidateSet('doctor', 'devices', 'formats', 'synthetic', 'camera')]
    [string]$Mode = 'doctor',
    [ValidateSet('listener', 'caller')]
    [string]$TransportMode = 'listener',
    [string]$FfmpegPath,
    [Alias('SrtServerAddress')]
    [string]$PhoneAddress,
    [ValidatePattern('^publish:[A-Za-z0-9_-]+$')]
    [string]$SrtStreamId,
    [string]$BindAddress,
    [ValidateRange(1, 65535)]
    [int]$Port = 9998,
    [string]$DeviceName,
    [string]$DeviceId,
    [ValidateRange(160, 3840)]
    [int]$Width = 1280,
    [ValidateRange(120, 2160)]
    [int]$Height = 720,
    [ValidateRange(1, 60)]
    [int]$Fps = 30,
    [ValidateRange(250, 50000)]
    [int]$VideoBitrateKbps = 1800,
    [ValidateSet('auto', 'libx264', 'h264_amf', 'h264_mf')]
    [string]$VideoEncoder = 'auto',
    [ValidateSet(0, 180)]
    [int]$CameraRotationDegrees = 0,
    [ValidateRange(1, 5000)]
    [int]$LatencyMilliseconds = 30,
    [ValidateRange(0, 3600)]
    [int]$RunDurationSeconds = 0,
    [ValidateRange(0, 5)]
    [int]$ReconnectAttempts = 5,
    [switch]$DisableDiscovery,
    [switch]$TraceFrames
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
    $previousErrorActionPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & $FfmpegPath @Arguments 2>&1 | ForEach-Object { $_.ToString() }
    } finally {
        $ErrorActionPreference = $previousErrorActionPreference
    }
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

function Get-DirectShowVideoDevices {
    $lines = @(Invoke-FfmpegListing @('-hide_banner', '-list_devices', 'true', '-f', 'dshow', '-i', 'dummy'))
    $devices = @()
    for ($index = 0; $index -lt $lines.Count; $index++) {
        if ($lines[$index] -match 'Alternative name\s+"') { continue }
        if ($lines[$index] -notmatch '"(?<name>[^"]+)"(?:\s+\((?<kind>[^)]*)\))?') { continue }
        if ($Matches['kind'] -eq 'audio') { continue }

        $displayName = $Matches.name
        $alternativeName = $null
        for ($next = $index + 1; $next -lt $lines.Count; $next++) {
            if ($lines[$next] -match 'Alternative name\s+"(?<value>[^"]+)"') {
                $alternativeName = $Matches.value
                break
            }
            if ($lines[$next] -match '"(?<name>[^"]+)"(?:\s+\((?<kind>[^)]*)\))?') { break }
        }

        $stableId = $null
        if ($alternativeName) {
            $sha = [System.Security.Cryptography.SHA256]::Create()
            try {
                $digest = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($alternativeName))
            } finally {
                $sha.Dispose()
            }
            $stableId = 'cam-' + ([System.BitConverter]::ToString($digest[0..5]).Replace('-', '').ToLowerInvariant())
        }

        $devices += [pscustomobject]@{
            DisplayName = $displayName
            Id = $stableId
            DeviceReference = if ($alternativeName) { $alternativeName } else { $displayName }
        }
    }
    return $devices
}

function Resolve-DirectShowVideoDevice {
    if ($DeviceId) {
        $matches = @(Get-DirectShowVideoDevices | Where-Object { $_.Id -eq $DeviceId })
        if ($matches.Count -ne 1) { throw "DeviceId '$DeviceId' was not found. Refresh it with -Mode devices." }
        return $matches[0]
    }
    if (-not $DeviceName) { throw 'Pass -DeviceId from -Mode devices, or an exact -DeviceName.' }
    $matches = @(Get-DirectShowVideoDevices | Where-Object { $_.DisplayName -eq $DeviceName })
    if ($matches.Count -gt 1) { throw "Several cameras share that name; select one with -DeviceId from -Mode devices." }
    if ($matches.Count -eq 1) { return $matches[0] }
    return [pscustomobject]@{ DisplayName = $DeviceName; Id = $null; DeviceReference = $DeviceName }
}

if ($Mode -eq 'devices') {
    Write-Host 'Cameras DirectShow disponiveis. Esta listagem nao inicia captura; o ID e um hash local do moniker.'
    $devices = @(Get-DirectShowVideoDevices)
    if ($devices.Count -eq 0) { Write-Host 'Nenhum dispositivo de video foi enumerado.' }
    foreach ($device in $devices) {
        $id = if ($device.Id) { $device.Id } else { 'ID estavel indisponivel' }
        Write-Output "$id`t$($device.DisplayName)"
    }
    exit 0
}

if ($Mode -eq 'formats') {
    $device = Resolve-DirectShowVideoDevice
    Write-Host "Formatos anunciados para $($device.DisplayName) ($($device.Id))"
    $formatLines = @(Invoke-FfmpegListing @('-hide_banner', '-list_options', 'true', '-f', 'dshow', '-i', "video=$($device.DeviceReference)"))
    $formatExit = $LASTEXITCODE
    if ($device.Id) {
        $formatLines = @($formatLines | ForEach-Object { $_.Replace($device.DeviceReference, $device.Id) })
    }
    $formatLines
    $advertisedModeCount = @($formatLines | Where-Object { $_ -match '\b(?:vcodec|pixel_format)=' }).Count
    if ($advertisedModeCount -eq 0 -or (($formatLines -join "`n") -match '(?i)could not find output pin|could not enumerate')) {
        throw 'FFmpeg could not query this DirectShow source. No camera stream was started.'
    }
    if ($formatExit -ne 0) {
        Write-Host "FFmpeg listed $advertisedModeCount advertised modes; its nonzero exit is expected after DirectShow enumeration."
    }
    exit 0
}

$requestedVideoEncoder = $VideoEncoder
$encoderListing = (Invoke-FfmpegListing @('-hide_banner', '-encoders') | Out-String)
$protocolListing = (Invoke-FfmpegListing @('-hide_banner', '-protocols') | Out-String)
if ($protocolListing -notmatch '(?m)^\s*srt\s*$') { throw 'This FFmpeg build does not include the SRT protocol.' }

if ($VideoEncoder -eq 'auto') {
    if ($encoderListing -match '(?m)\blibx264\b') {
        $VideoEncoder = 'libx264'
    } elseif ($encoderListing -match '(?m)\bh264_mf\b') {
        $VideoEncoder = 'h264_mf'
    } else {
        throw 'FFmpeg needs libx264 or Media Foundation h264_mf for automatic H.264 encoding.'
    }
}

$encoderPattern = '(?m)\b' + [regex]::Escape($VideoEncoder) + '\b'
if ($encoderListing -notmatch $encoderPattern) {
    throw "The selected H.264 encoder '$VideoEncoder' is not present in this FFmpeg build."
}

switch ($VideoEncoder) {
    'libx264' {
        $videoEncoder = 'libx264'
        $encoderOptions = @('-preset', 'ultrafast', '-tune', 'zerolatency')
    }
    'h264_amf' {
        $videoEncoder = 'h264_amf'
        $encoderOptions = @('-usage', 'ultralowlatency', '-quality', 'speed', '-rc', 'vbr_latency', '-latency', '1', '-async_depth', '1')
    }
    'h264_mf' {
        $videoEncoder = 'h264_mf'
        $encoderOptions = @('-scenario', 'live_streaming', '-rate_control', 'ld_vbr')
    }
    default { throw "Unsupported H.264 encoder selection '$VideoEncoder'." }
}

if ($Mode -eq 'doctor') {
    $version = (Invoke-FfmpegListing @('-hide_banner', '-version') | Select-Object -First 1)
    Write-Host "FFmpeg: $version"
    Write-Host "SRT: available; H.264 encoder: $videoEncoder (requested: $requestedVideoEncoder)"
    Write-Host 'Capture backend: DirectShow (dshow); use -Mode devices to enumerate without starting capture.'
    Write-Host "SRT retries: up to $ReconnectAttempts with 1, 2, 4, 8, and 15 second delays."
    Write-Host 'Recommended topology: PC listener, Android caller (-TransportMode listener).'
    Write-Host 'Network policy: local IPv4 only; this agent never edits Windows Firewall rules.'
    exit 0
}

if ($TransportMode -eq 'caller') {
    if (-not $PhoneAddress -or -not (Test-LocalIPv4 $PhoneAddress)) {
        throw 'For -TransportMode caller, pass -PhoneAddress as the REDMAGIC private IPv4 address.'
    }
} else {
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
}
$latencyMicroseconds = $LatencyMilliseconds * 1000
if ($TraceFrames -and $Mode -notin @('synthetic', 'camera')) {
    throw '-TraceFrames is supported only by synthetic or camera sources.'
}
$device = if ($Mode -eq 'camera') { Resolve-DirectShowVideoDevice } else { $null }

$arguments = @('-hide_banner', '-loglevel', 'info', '-fflags', '+nobuffer', '-flags', 'low_delay')
if ($Mode -eq 'synthetic') {
    $arguments += @('-stats_period', '0.1')
    $arguments += @('-re', '-f', 'lavfi', '-i', "testsrc2=size=${Width}x${Height}:rate=${Fps}")
    $filterParts = @(
        "drawtext=fontfile='C\:/Windows/Fonts/arial.ttf':text='NX809J frame %{n}':fontcolor=white:fontsize=36:box=1:boxcolor=black@0.65:x=32:y=32",
        'drawbox=x=32:y=96:w=264:h=32:color=black:t=fill'
    )
    for ($bit = 0; $bit -lt 16; $bit++) {
        $bitX = 34 + (16 * $bit)
        $divisor = 1 -shl $bit
        $filterParts += "drawbox=x=${bitX}:y=100:w=10:h=24:color=white:t=fill:enable='gte(mod(floor(n/${divisor}),2),1)'"
    }
    if ($TraceFrames) { $filterParts += 'showinfo' }
    $filter = $filterParts -join ','
    $arguments += @('-vf', $filter)
    Write-Host "Fonte sintetica ${Width}x${Height}@${Fps}; bitrate pedido ${VideoBitrateKbps} kb/s; encoder $videoEncoder; webcam nao utilizada; marcador binario de 16 bits ativo."
    if ($TraceFrames) { Write-Host 'TraceFrames enabled: source-frame events use the PC monotonic Stopwatch clock.' }
} else {
    $arguments += @('-f', 'dshow', '-video_size', "${Width}x${Height}", '-framerate', "$Fps", '-i', "video=$($device.DeviceReference)")
    $filterParts = @()
    if ($CameraRotationDegrees -eq 180) { $filterParts += @('hflip', 'vflip') }
    if ($TraceFrames) {
        $filterParts += 'drawbox=x=32:y=96:w=264:h=32:color=black:t=fill'
        for ($bit = 0; $bit -lt 16; $bit++) {
            $bitX = 34 + (16 * $bit)
            $divisor = 1 -shl $bit
            $filterParts += "drawbox=x=${bitX}:y=100:w=10:h=24:color=white:t=fill:enable='gte(mod(floor(n/${divisor}),2),1)'"
        }
        $filterParts += 'showinfo'
        Write-Host 'TraceFrames enabled on the physical camera: a temporary 16-bit marker is overlaid in memory and the returned video is discarded.'
    }
    if ($filterParts.Count) { $arguments += @('-vf', ($filterParts -join ',')) }
    Write-Host "Captura DirectShow solicitada: $($device.DisplayName) - ${Width}x${Height}@${Fps}; bitrate pedido ${VideoBitrateKbps} kb/s; encoder $videoEncoder; rotacao no PC: ${CameraRotationDegrees} graus. Confirme o modo negociado no log FFmpeg."
}

$arguments += @('-an', '-c:v', $videoEncoder)
$arguments += $encoderOptions
$bufferSizeKbps = $VideoBitrateKbps * 2
$arguments += @('-b:v', "${VideoBitrateKbps}k", '-maxrate:v', "${VideoBitrateKbps}k", '-bufsize:v', "${bufferSizeKbps}k")
if ($videoEncoder -ne 'h264_mf') { $arguments += @('-profile:v', 'main') }
$arguments += @(
    '-g', "$Fps", '-bf', '0', '-pix_fmt', 'yuv420p',
    '-flush_packets', '1', '-f', 'mpegts'
)
if ($TransportMode -eq 'listener') {
    $endpoint = "srt://${BindAddress}:${Port}?mode=listener&latency=${latencyMicroseconds}&payload_size=1316&transtype=live&messageapi=1"
    $arguments += $endpoint
    Write-Host "Listener SRT PC ${BindAddress}:${Port}; o telefone deve conectar como caller."
    Write-Host "No app Android: srt://${BindAddress}:${Port}?mode=caller&latency=${latencyMicroseconds}&payload_size=1316&transtype=live&messageapi=1"
} else {
    $streamIdQuery = if ($SrtStreamId) { "&streamid=$SrtStreamId" } else { '' }
    $endpoint = "srt://${PhoneAddress}:${Port}?mode=caller&latency=${latencyMicroseconds}&payload_size=1316&transtype=live&messageapi=1$streamIdQuery"
    $arguments += $endpoint
    if ($SrtStreamId) {
        Write-Host "Publicando MPEG-TS/H.264 em $PhoneAddress`:$Port com streamid $SrtStreamId usando $videoEncoder; latencia SRT ${LatencyMilliseconds} ms."
    } else {
        Write-Host "Enviando MPEG-TS/H.264 por SRT para ${PhoneAddress}:${Port} usando $videoEncoder; latencia SRT ${LatencyMilliseconds} ms."
    }
}
Write-Host 'No audio e enviado ao telefone; mantenha o audio no PC/OBS conforme a arquitetura atual.'
Write-Host 'Este agente nao altera o Firewall. Se a conexao for bloqueada, encerre e configure a regra local manualmente.'
$discoveryJob = $null
if (-not $DisableDiscovery -and $TransportMode -eq 'listener' -and $Mode -in @('synthetic', 'camera') -and $BindAddress -notlike '127.*') {
    $discoveryJob = Start-Job -ArgumentList @($BindAddress, $Port, $LatencyMilliseconds, $Width, $Height, $Fps) -ScriptBlock {
        param($SourceAddress, $SrtPort, $LatencyMs, $FrameWidth, $FrameHeight, $FrameRate)
        $ErrorActionPreference = 'Stop'
        $group = [System.Net.IPAddress]::Parse('239.255.42.99')
        $target = [System.Net.IPEndPoint]::new($group, 39710)
        $source = [System.Net.IPAddress]::Parse($SourceAddress)
        $client = [System.Net.Sockets.UdpClient]::new([System.Net.IPEndPoint]::new($source, 0))
        $client.MulticastLoopback = $false
        $client.Ttl = 1
        $announcement = @{
            service = 'snapdragon-webcam-lab'
            version = 1
            role = 'pc'
            srt_port = [int]$SrtPort
            latency_ms = [int]$LatencyMs
            width = [int]$FrameWidth
            height = [int]$FrameHeight
            fps = [int]$FrameRate
        } | ConvertTo-Json -Compress
        $payload = [System.Text.Encoding]::UTF8.GetBytes($announcement)
        try {
            while ($true) {
                [void]$client.Send($payload, $payload.Length, $target)
                Start-Sleep -Seconds 1
            }
        } finally {
            $client.Dispose()
        }
    }
    $discoveryStartupClock = [System.Diagnostics.Stopwatch]::StartNew()
    while ($discoveryJob.State -eq 'NotStarted' -and $discoveryStartupClock.Elapsed.TotalSeconds -lt 5) {
        Start-Sleep -Milliseconds 100
        $discoveryJob = Get-Job -Id $discoveryJob.Id
    }
    if ($discoveryJob.State -ne 'Running') {
        $jobError = Receive-Job -Job $discoveryJob -Keep 2>&1 | Out-String
        Stop-Job -Job $discoveryJob -ErrorAction SilentlyContinue
        Remove-Job -Job $discoveryJob -Force -ErrorAction SilentlyContinue
        throw "PC multicast discovery failed to start: $jobError"
    }
    Write-Host 'Descoberta local ativa: multicast UDP 239.255.42.99:39710; o app Android preenche os enderecos sem conectar automaticamente.'
}
$durationClock = [System.Diagnostics.Stopwatch]::StartNew()
$retryDelaysSeconds = @(1, 2, 4, 8, 15)
$retryIndex = 0
$finalExitCode = 0
$previousErrorActionPreference = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
try {
    while ($true) {
        $attemptArguments = @($arguments)
        if ($RunDurationSeconds -gt 0) {
            $remainingSeconds = [int][Math]::Ceiling($RunDurationSeconds - $durationClock.Elapsed.TotalSeconds)
            if ($remainingSeconds -le 0) { break }
            $outputUrl = $attemptArguments[-1]
            $attemptArguments = $attemptArguments[0..($attemptArguments.Count - 2)] + @('-t', "$remainingSeconds", $outputUrl)
        }

        Write-Host "Tentativa SRT $($retryIndex + 1)/$($ReconnectAttempts + 1)."
        $attemptClock = [System.Diagnostics.Stopwatch]::StartNew()
        $traceInputStartSeconds = $null
        Write-Host "ffmpeg_attempt_start_utc=$([DateTimeOffset]::UtcNow.ToString('O'))"
        & $FfmpegPath @attemptArguments 2>&1 | ForEach-Object {
            $line = $_.ToString()
            if ($TraceFrames -and $Mode -eq 'camera' -and $line -match 'Video:.*?\bstart\s+(?<start>-?\d+(?:\.\d+)?)') {
                $traceInputStartSeconds = [double]::Parse($Matches.start, [System.Globalization.CultureInfo]::InvariantCulture)
            }
            if ($TraceFrames -and $line -match 'Parsed_showinfo_\d+ @ .*?\bn:\s*(?<frame>\d+)\s+pts:.*?\bpts_time:(?<pts>-?\d+(?:\.\d+)?)') {
                $frameId = [int]$Matches.frame
                $framePtsSeconds = [double]::Parse($Matches.pts, [System.Globalization.CultureInfo]::InvariantCulture)
                $observedQpc = [System.Diagnostics.Stopwatch]::GetTimestamp()
                if ($Mode -eq 'camera' -and $null -ne $traceInputStartSeconds) {
                    $sourceQpc = [long][Math]::Round(($traceInputStartSeconds + $framePtsSeconds) * [double][System.Diagnostics.Stopwatch]::Frequency)
                } elseif ($Mode -eq 'synthetic') {
                    $sourceQpc = $observedQpc
                } else {
                    $sourceQpc = 0
                }
                if ($sourceQpc -gt 0) {
                    $line = "source_frame_qpc=$sourceQpc frame_id=$frameId trace_observed_qpc=$observedQpc $line"
                }
            }
            if ($Mode -eq 'camera' -and $device.Id) {
                $line = $line.Replace($device.DeviceReference, $device.Id)
            }
            Write-Output $line
        }
        $finalExitCode = $LASTEXITCODE
        if (($finalExitCode -eq 0 -and $TransportMode -eq 'listener') -or $attemptClock.Elapsed.TotalSeconds -ge 5) {
            $retryIndex = 0
        }
        $durationElapsed = $RunDurationSeconds -gt 0 -and $durationClock.Elapsed.TotalSeconds -ge $RunDurationSeconds
        if ($durationElapsed -or ($finalExitCode -eq 0 -and $TransportMode -eq 'caller')) { break }
        if ($retryIndex -ge $ReconnectAttempts) { break }

        $delaySeconds = $retryDelaysSeconds[$retryIndex]
        $retryIndex++
        Write-Warning "FFmpeg terminou com codigo $finalExitCode; nova tentativa em $delaySeconds s. Ctrl+C encerra o agente."
        Start-Sleep -Seconds $delaySeconds
    }
} finally {
    if ($discoveryJob) {
        Stop-Job -Job $discoveryJob -ErrorAction SilentlyContinue
        Remove-Job -Job $discoveryJob -Force -ErrorAction SilentlyContinue
    }
    $ErrorActionPreference = $previousErrorActionPreference
}
exit $finalExitCode
