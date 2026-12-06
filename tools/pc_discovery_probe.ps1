[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$PcAddress,
    [ValidateRange(1, 65535)]
    [int]$SrtPort = 39712,
    [ValidateRange(20, 5000)]
    [int]$LatencyMilliseconds = 30,
    [ValidateRange(160, 3840)]
    [int]$Width = 1280,
    [ValidateRange(120, 2160)]
    [int]$Height = 720,
    [ValidateRange(1, 60)]
    [int]$Fps = 30,
    [ValidateRange(1, 120)]
    [int]$DurationSeconds = 8
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$sourceAddress = [System.Net.IPAddress]::Parse($PcAddress)
if ($sourceAddress.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
    throw 'PcAddress must be a private IPv4 address assigned to this PC.'
}

$octets = $sourceAddress.GetAddressBytes()
$isPrivate = $octets[0] -eq 10 -or
    ($octets[0] -eq 172 -and $octets[1] -ge 16 -and $octets[1] -le 31) -or
    ($octets[0] -eq 192 -and $octets[1] -eq 168)
if (-not $isPrivate) { throw 'PcAddress must be a private IPv4 address assigned to this PC.' }

$localAddress = Get-NetIPAddress -AddressFamily IPv4 -IPAddress $PcAddress -ErrorAction SilentlyContinue
if (-not $localAddress) { throw 'PcAddress is not assigned to a local PC interface.' }

$announcement = @{
    service = 'snapdragon-webcam-lab'
    version = 1
    role = 'pc'
    srt_port = $SrtPort
    latency_ms = $LatencyMilliseconds
    width = $Width
    height = $Height
    fps = $Fps
} | ConvertTo-Json -Compress
$payload = [System.Text.Encoding]::UTF8.GetBytes($announcement)
$group = [System.Net.IPAddress]::Parse('239.255.42.99')
$target = [System.Net.IPEndPoint]::new($group, 39710)
$client = [System.Net.Sockets.UdpClient]::new([System.Net.Sockets.AddressFamily]::InterNetwork)

try {
    $client.Client.Bind([System.Net.IPEndPoint]::new($sourceAddress, 0))
    $client.MulticastLoopback = $false
    $client.Ttl = 1

    Write-Host "Anúncio multicast sintético por ${DurationSeconds}s em 239.255.42.99:39710."
    Write-Host 'Não há listener SRT, FFmpeg, câmera, conexão de vídeo ou alteração de Firewall neste probe.'
    Write-Host 'O app pode mostrar o agente; não toque em Conectar durante este teste.'

    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    $sent = 0
    $nextSendMs = 0.0
    while ($clock.Elapsed.TotalSeconds -lt $DurationSeconds) {
        [void]$client.Send($payload, $payload.Length, $target)
        $sent++
        $nextSendMs += 1000.0
        $sleepMs = [int][Math]::Ceiling($nextSendMs - $clock.Elapsed.TotalMilliseconds)
        if ($sleepMs -gt 0) { Start-Sleep -Milliseconds $sleepMs }
    }
    Write-Host "Anúncios enviados: $sent; interface local: $($localAddress.InterfaceAlias)."
} finally {
    $client.Dispose()
}
