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
    [int]$DurationSeconds = 18,
    [switch]$ObsOnly,
    [string]$ObsPath = 'C:\Program Files\obs-studio\bin\64bit\obs64.exe'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$packageName = 'com.codingbr.snapdragonweblab'
$activityName = "$packageName/.MainActivity"
$debugAction = "$packageName.DEBUG_CONNECT"
$inputExtra = 'debug_input_endpoint'
$outputExtra = 'debug_output_endpoint'
$obsConfigRoot = Join-Path $env:APPDATA 'obs-studio'
$websocketConfigPath = Join-Path $obsConfigRoot 'plugin_config\obs-websocket\config.json'
$userConfigPath = Join-Path $obsConfigRoot 'user.ini'
$globalConfigPath = Join-Path $obsConfigRoot 'global.ini'
$sceneCollectionPath = $null
$sceneCollectionFile = $null
$agentScript = Join-Path $PSScriptRoot 'pc_agent.ps1'
$testDirectory = Join-Path $env:TEMP ("snapdragon-obs-roundtrip-" + [guid]::NewGuid().ToString('N'))
$obsStdout = Join-Path $testDirectory 'obs.stdout.log'
$obsStderr = Join-Path $testDirectory 'obs.stderr.log'
$agentStdout = Join-Path $testDirectory 'agent.stdout.log'
$agentStderr = Join-Path $testDirectory 'agent.stderr.log'

function Test-PrivateIPv4([string]$Address) {
    $parsed = $null
    if (-not [System.Net.IPAddress]::TryParse($Address, [ref]$parsed) -or
        $parsed.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) { return $false }
    $octets = $Address.Split('.') | ForEach-Object { [int]$_ }
    return $octets[0] -eq 10 -or
        ($octets[0] -eq 172 -and $octets[1] -ge 16 -and $octets[1] -le 31) -or
        ($octets[0] -eq 192 -and $octets[1] -eq 168)
}

function Invoke-Adb([string[]]$Arguments) {
    $adbArguments = @()
    if ($Serial) { $adbArguments += @('-s', $Serial) }
    $adbArguments += $Arguments
    $previousErrorActionPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $output = & adb @adbArguments 2>&1
        $adbExitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previousErrorActionPreference
    }
    if ($adbExitCode -ne 0) { throw "ADB failed ($adbExitCode): $($output -join "`n")" }
    return ($output | ForEach-Object { $_.ToString() }) -join "`n"
}

function Assert-PhoneUnlocked {
    $windowState = Invoke-Adb @('shell', 'dumpsys', 'window')
    if ($windowState -match 'mDreamingLockscreen=true|mShowingLockscreen=true') {
        throw 'NX809J is locked. Unlock it manually before starting this synthetic OBS test.'
    }
    if ($windowState -notmatch 'mDreamingLockscreen=false|mShowingLockscreen=false') {
        throw 'Could not verify that NX809J is unlocked; refusing to start the Activity.'
    }
}

function Stop-ProcessTree([int]$RootProcessId) {
    $children = @(Get-CimInstance Win32_Process -Filter "ParentProcessId = $RootProcessId" -ErrorAction SilentlyContinue)
    Stop-Process -Id $RootProcessId -Force -ErrorAction SilentlyContinue
    foreach ($child in $children) {
        if ($child.Name -ieq 'ffmpeg.exe') {
            Stop-Process -Id $child.ProcessId -Force -ErrorAction SilentlyContinue
        }
    }
}

function Send-ObsMessage([hashtable]$Message) {
    $json = $Message | ConvertTo-Json -Depth 80 -Compress
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
    $segment = [System.ArraySegment[byte]]::new($bytes)
    [void]$script:obsSocket.SendAsync(
        $segment,
        [System.Net.WebSockets.WebSocketMessageType]::Text,
        $true,
        [System.Threading.CancellationToken]::None
    ).GetAwaiter().GetResult()
}

function Receive-ObsMessage([int]$TimeoutSeconds = 15) {
    $stream = [System.IO.MemoryStream]::new()
    $buffer = New-Object byte[] 65536
    $cancellation = [System.Threading.CancellationTokenSource]::new($TimeoutSeconds * 1000)
    try {
        do {
            $segment = [System.ArraySegment[byte]]::new($buffer)
            $result = $script:obsSocket.ReceiveAsync($segment, $cancellation.Token).GetAwaiter().GetResult()
            if ($result.MessageType -eq [System.Net.WebSockets.WebSocketMessageType]::Close) {
                throw 'OBS closed the WebSocket connection.'
            }
            $stream.Write($buffer, 0, $result.Count)
        } while (-not $result.EndOfMessage)
        return [System.Text.Encoding]::UTF8.GetString($stream.ToArray()) | ConvertFrom-Json
    } finally {
        $cancellation.Dispose()
        $stream.Dispose()
    }
}

function Get-Sha256Base64([string]$Value) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($Value)
        return [Convert]::ToBase64String($sha.ComputeHash($bytes))
    } finally { $sha.Dispose() }
}

function Connect-ObsWebSocket([int]$Port, [string]$Password) {
    $script:obsSocket = [System.Net.WebSockets.ClientWebSocket]::new()
    $script:obsSocket.Options.AddSubProtocol('obswebsocket.json')
    [void]$script:obsSocket.ConnectAsync([uri]"ws://127.0.0.1:$Port", [System.Threading.CancellationToken]::None).GetAwaiter().GetResult()

    $hello = Receive-ObsMessage
    if ($hello.op -ne 0) { throw 'OBS WebSocket did not send a Hello message.' }
    $identify = @{ rpcVersion = [int]$hello.d.rpcVersion; eventSubscriptions = 0 }
    if ($hello.d.authentication) {
        $saltedSecret = Get-Sha256Base64 ($Password + [string]$hello.d.authentication.salt)
        $identify.authentication = Get-Sha256Base64 ($saltedSecret + [string]$hello.d.authentication.challenge)
    }
    Send-ObsMessage @{ op = 1; d = $identify }
    $identified = Receive-ObsMessage
    if ($identified.op -ne 2) { throw 'OBS WebSocket authentication or protocol negotiation failed.' }
}

function Invoke-ObsRequest([string]$RequestType, [hashtable]$RequestData = @{}) {
    $requestId = [guid]::NewGuid().ToString('N')
    Send-ObsMessage @{ op = 6; d = @{ requestType = $RequestType; requestId = $requestId; requestData = $RequestData } }
    while ($true) {
        $message = Receive-ObsMessage
        if ($message.op -ne 7 -or $message.d.requestId -ne $requestId) { continue }
        if (-not $message.d.requestStatus.result) {
            $code = $message.d.requestStatus.code
            $comment = $message.d.requestStatus.comment
            throw "OBS request '$RequestType' failed ($code): $comment"
        }
        if ($message.d.PSObject.Properties.Match('responseData').Count -gt 0) {
            return $message.d.responseData
        }
        return @{}
    }
}

function Get-PngDimensions([byte[]]$Bytes) {
    if ($Bytes.Length -lt 24 -or $Bytes[0] -ne 137 -or $Bytes[1] -ne 80 -or $Bytes[2] -ne 78 -or $Bytes[3] -ne 71) {
        throw 'OBS screenshot response was not a PNG image.'
    }
    $width = ([int]$Bytes[16] * 16777216) + ([int]$Bytes[17] * 65536) + ([int]$Bytes[18] * 256) + [int]$Bytes[19]
    $height = ([int]$Bytes[20] * 16777216) + ([int]$Bytes[21] * 65536) + ([int]$Bytes[22] * 256) + [int]$Bytes[23]
    return @($width, $height)
}

function Get-IniValue([string]$Path, [string]$Section, [string]$Key) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    $activeSection = ''
    foreach ($line in Get-Content -LiteralPath $Path) {
        $trimmed = $line.Trim()
        if ($trimmed -match '^\[(?<name>[^\]]+)\]$') {
            $activeSection = $Matches.name
            continue
        }
        if ($activeSection -eq $Section -and $trimmed -match ('^' + [regex]::Escape($Key) + '=(?<value>.*)$')) {
            return $Matches.value.Trim()
        }
    }
    return $null
}

if (-not (Test-PrivateIPv4 $PcAddress)) { throw 'PcAddress must be the PC RFC1918 IPv4 address reachable by the phone.' }
if ($InputPort -eq $OutputPort) { throw 'InputPort and OutputPort must be different.' }
if (-not (Test-Path -LiteralPath $ObsPath -PathType Leaf)) { throw "OBS Studio executable was not found: $ObsPath" }
if (-not (Test-Path -LiteralPath $websocketConfigPath -PathType Leaf)) { throw 'OBS WebSocket configuration was not found.' }
$sceneCollectionFile = Get-IniValue $userConfigPath 'Basic' 'SceneCollectionFile'
$sceneCollectionsRoot = Get-IniValue $globalConfigPath 'Locations' 'SceneCollections'
if ([string]::IsNullOrWhiteSpace($sceneCollectionsRoot)) { $sceneCollectionsRoot = $env:APPDATA }
if ([string]::IsNullOrWhiteSpace($sceneCollectionFile)) { throw 'Could not find the active OBS scene collection in user.ini.' }
$sceneCollectionPath = Join-Path (Join-Path (Join-Path $sceneCollectionsRoot 'obs-studio') 'basic\scenes') $sceneCollectionFile
if (-not (Test-Path -LiteralPath $sceneCollectionPath -PathType Leaf)) { throw 'The active OBS scene collection file was not found.' }
if (-not (Test-Path -LiteralPath $agentScript -PathType Leaf)) { throw "PC agent script was not found: $agentScript" }
if (Get-Process obs64 -ErrorAction SilentlyContinue) { throw 'OBS is already running; refusing to change its active configuration.' }

if (-not $ObsOnly) {
    if (-not (Get-Command adb -ErrorAction SilentlyContinue)) { throw 'ADB was not found in PATH.' }
    $devicesOutput = & adb devices
    if ($LASTEXITCODE -ne 0) { throw 'Could not list ADB devices.' }
    $connectedSerials = @($devicesOutput | Where-Object { $_ -match '^\S+\s+device$' } | ForEach-Object { ($_ -split '\s+')[0] })
    if (-not $Serial) {
        if ($connectedSerials.Count -ne 1) { throw "Connect exactly one authorized device or pass -Serial. Found $($connectedSerials.Count)." }
        $Serial = $connectedSerials[0]
    } elseif ($Serial -notin $connectedSerials) {
        throw "ADB device '$Serial' is not connected and authorized."
    }
    Assert-PhoneUnlocked
    $packageInfo = Invoke-Adb @('shell', 'dumpsys', 'package', $packageName)
    if ($packageInfo -notmatch 'versionName=0\.9\.3' -or $packageInfo -notmatch 'versionCode=21') {
        throw 'Install Snapdragon Webcam Lab 0.9.3 before this test.'
    }
    [void](Invoke-Adb @('shell', 'run-as', $packageName, 'id'))
}
[void](New-Item -ItemType Directory -Path $testDirectory)

$originalWebsocketConfig = [System.IO.File]::ReadAllBytes($websocketConfigPath)
$originalSceneCollection = [System.IO.File]::ReadAllBytes($sceneCollectionPath)
$obsConfig = [System.IO.File]::ReadAllText($websocketConfigPath) | ConvertFrom-Json
$portProbe = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
$portProbe.Start()
$obsPort = [int]([System.Net.IPEndPoint]$portProbe.LocalEndpoint).Port
$portProbe.Stop()
$randomBytes = New-Object byte[] 32
$randomGenerator = [System.Security.Cryptography.RandomNumberGenerator]::Create()
try { $randomGenerator.GetBytes($randomBytes) } finally { $randomGenerator.Dispose() }
$obsPassword = [Convert]::ToBase64String($randomBytes)
$script:obsSocket = $null
$obsProcess = $null
$agent = $null
$activityStarted = $false
$testSceneName = $null
$testInputName = $null
$originalProgramScene = $null
$sceneCreated = $false
$inputCreated = $false
$success = $false
$sampleHashes = [System.Collections.Generic.List[string]]::new()
$sampleDimensions = [System.Collections.Generic.List[string]]::new()
$mediaState = 'unavailable'
$activeFps = $null
$phoneDiagnosticsPath = Join-Path $testDirectory 'phone.srt_diagnostics.log'

try {
    $obsConfig.server_enabled = $true
    $obsConfig.server_port = $obsPort
    $obsConfig.auth_required = $true
    $obsConfig.server_password = $obsPassword
    [System.IO.File]::WriteAllText(
        $websocketConfigPath,
        ($obsConfig | ConvertTo-Json -Depth 20),
        [System.Text.UTF8Encoding]::new($false)
    )
    $obsProcess = Start-Process -FilePath $ObsPath -WorkingDirectory (Split-Path -Parent $ObsPath) -WindowStyle Normal `
        -RedirectStandardOutput $obsStdout -RedirectStandardError $obsStderr -PassThru

    $serverReady = $false
    for ($attempt = 0; $attempt -lt 60; $attempt++) {
        $probe = [System.Net.Sockets.TcpClient]::new()
        try {
            $probe.Connect('127.0.0.1', $obsPort)
            $serverReady = $true
            break
        } catch {
            Start-Sleep -Milliseconds 500
        } finally { $probe.Dispose() }
        $obsProcess.Refresh()
        if ($obsProcess.HasExited) { throw "OBS exited during startup. Inspect $obsStderr" }
    }
    if (-not $serverReady) { throw "OBS WebSocket did not start on localhost port $obsPort. Inspect $obsStderr" }
    Connect-ObsWebSocket -Port $obsPort -Password $obsPassword

    $version = Invoke-ObsRequest 'GetVersion'
    $available = @()
    if ($version.PSObject.Properties.Match('availableRequests').Count -gt 0) {
        $available = @($version.availableRequests)
    }
    foreach ($required in @('CreateScene','CreateInput','GetSourceScreenshot','RemoveInput','RemoveScene','SetCurrentProgramScene','GetCurrentProgramScene','GetSceneCollectionList')) {
        if ($available.Count -gt 0 -and $required -notin $available) { throw "This OBS build does not expose the required request '$required'." }
    }
    $originalProgramScene = (Invoke-ObsRequest 'GetCurrentProgramScene').currentProgramSceneName
    $collection = Invoke-ObsRequest 'GetSceneCollectionList'
    $savedCollection = [System.IO.File]::ReadAllText($sceneCollectionPath) | ConvertFrom-Json
    if ([string]$collection.currentSceneCollectionName -ne [string]$savedCollection.name) {
        throw 'The currently loaded OBS scene collection differs from the backed-up collection; refusing to continue.'
    }

    $suffix = [guid]::NewGuid().ToString('N').Substring(0, 8)
    $testSceneName = "Codex synthetic $suffix"
    $testInputName = "Codex SRT source $suffix"
    [void](Invoke-ObsRequest 'CreateScene' @{ sceneName = $testSceneName })
    $sceneCreated = $true

    $defaults = Invoke-ObsRequest 'GetInputDefaultSettings' @{ inputKind = 'ffmpeg_source' }
    $inputSettings = @{}
    if ($defaults.PSObject.Properties.Match('defaultInputSettings').Count -gt 0 -and $defaults.defaultInputSettings) {
        foreach ($property in $defaults.defaultInputSettings.PSObject.Properties) {
            $inputSettings[$property.Name] = $property.Value
        }
    }
    $inputSettings['input'] = "srt://${PcAddress}:${OutputPort}?mode=listener&latency=120000&payload_size=1316&transtype=live&messageapi=1"
    $inputSettings['input_format'] = 'mpegts'
    $inputSettings['is_local_file'] = $false
    [void](Invoke-ObsRequest 'CreateInput' @{
        sceneName = $testSceneName
        inputName = $testInputName
        inputKind = 'ffmpeg_source'
        inputSettings = $inputSettings
        sceneItemEnabled = $true
    })
    $inputCreated = $true
    [void](Invoke-ObsRequest 'SetCurrentProgramScene' @{ sceneName = $testSceneName })

    if ($ObsOnly) {
        $agentArguments = @(
            '-NoProfile', '-File', $agentScript,
            '-Mode', 'synthetic', '-TransportMode', 'caller',
            '-PhoneAddress', $PcAddress, '-Port', "$OutputPort",
            '-RunDurationSeconds', "$DurationSeconds"
        )
    } else {
        $agentArguments = @(
            '-NoProfile', '-File', $agentScript,
            '-Mode', 'synthetic', '-TransportMode', 'listener',
            '-BindAddress', $PcAddress, '-Port', "$InputPort"
        )
    }
    $agent = Start-Process -FilePath 'powershell.exe' -ArgumentList $agentArguments -WindowStyle Hidden `
        -RedirectStandardOutput $agentStdout -RedirectStandardError $agentStderr -PassThru
    Start-Sleep -Seconds 2
    $agent.Refresh()
    if ($agent.HasExited) { throw "PC synthetic source exited early. Inspect $agentStderr" }

    if (-not $ObsOnly) {
        Assert-PhoneUnlocked
        $inputUrl = "srt://${PcAddress}:${InputPort}?mode=caller"
        $outputUrl = "srt://${PcAddress}:${OutputPort}?mode=caller"
        $remoteCommand = "am start -n $activityName -a $debugAction --es $inputExtra '$inputUrl' --es $outputExtra '$outputUrl'"
        $activityStarted = $true
        [void](Invoke-Adb @('shell', $remoteCommand))
    }

    $mediaRequestAvailable = 'GetMediaInputStatus' -in $available
    if ($mediaRequestAvailable -and -not $ObsOnly) {
        for ($attempt = 0; $attempt -lt 8; $attempt++) {
            try {
                $status = Invoke-ObsRequest 'GetMediaInputStatus' @{ inputName = $testInputName }
                $mediaState = [string]$status.mediaState
                if ($mediaState -eq 'OBS_MEDIA_STATE_PLAYING') { break }
            } catch { }
            Start-Sleep -Seconds 1
        }
    }

    $sampleCount = [Math]::Max(4, [Math]::Min(8, [int][Math]::Floor($DurationSeconds / 3)))
    $sampleIntervalSeconds = [Math]::Max(1, [int][Math]::Floor($DurationSeconds / $sampleCount))
    for ($sample = 0; $sample -lt $sampleCount; $sample++) {
        Start-Sleep -Seconds $sampleIntervalSeconds
        $screenshot = Invoke-ObsRequest 'GetSourceScreenshot' @{
            sourceName = $testInputName
            imageFormat = 'png'
            imageWidth = 1280
            imageHeight = 720
        }
        $imageData = [string]$screenshot.imageData
        $base64 = if ($imageData.Contains(',')) { $imageData.Substring($imageData.IndexOf(',') + 1) } else { $imageData }
        $imageBytes = [Convert]::FromBase64String($base64)
        $dimensions = Get-PngDimensions $imageBytes
        [void]$sampleDimensions.Add("$($dimensions[0])x$($dimensions[1])")
        $sha = [System.Security.Cryptography.SHA256]::Create()
        try { [void]$sampleHashes.Add(([BitConverter]::ToString($sha.ComputeHash($imageBytes))).Replace('-', '')) } finally { $sha.Dispose() }
    }

    if ('GetStats' -in $available) {
        try { $activeFps = (Invoke-ObsRequest 'GetStats').activeFps } catch { }
    }
    if (-not $ObsOnly) {
        $phoneDiagnostics = Invoke-Adb @('shell', 'run-as', $packageName, 'cat', 'files/srt_diagnostics.log')
        [System.IO.File]::WriteAllText($phoneDiagnosticsPath, $phoneDiagnostics, [System.Text.UTF8Encoding]::new($false))
        $phoneInputSeen = $phoneDiagnostics -match 'input_video_size=1280x720'
        $phoneEncoderSeen = $phoneDiagnostics -match 'encoder_surface_frame_submitted count=[1-9]\d*'
        $phonePreviewSeen = $phoneDiagnostics -match 'preview_surface_frame_submitted count=[1-9]\d*'
        $phoneOutputOpenSeen = $phoneDiagnostics -match 'output_open value=true'
        $phoneOutputStreamingSeen = $phoneDiagnostics -match 'output_streaming value=true'
    }
    $uniqueHashes = @($sampleHashes | Select-Object -Unique).Count
    $all1280x720 = @($sampleDimensions | Where-Object { $_ -eq '1280x720' }).Count -eq $sampleDimensions.Count

    Write-Host "OBS Studio $($version.obsVersion); obs-websocket $($version.obsWebSocketVersion)"
    Write-Host "Temporary test scene: $testSceneName"
    Write-Host "OBS media state: $mediaState"
    Write-Host "OBS source screenshots: $($sampleHashes.Count); unique frame hashes: $uniqueHashes"
    Write-Host "OBS source screenshot dimensions: $($sampleDimensions -join ', ')"
    Write-Host "OBS active FPS: $activeFps"
    if (-not $ObsOnly) {
        Write-Host "Android input 1280x720: $phoneInputSeen"
        Write-Host "Android encoder submissions observed: $phoneEncoderSeen"
        Write-Host "Android preview submissions observed: $phonePreviewSeen"
        Write-Host "Android output opened/streaming: $phoneOutputOpenSeen/$phoneOutputStreamingSeen"
        Write-Host "Temporary phone diagnostics: $phoneDiagnosticsPath"
    }
    Write-Host 'No OBS recording or audio capture was started; only synthetic source frames were sampled.'

    if ($sampleHashes.Count -lt 4 -or $uniqueHashes -lt 3 -or -not $all1280x720 -or
        (-not $ObsOnly -and (-not $phoneInputSeen -or -not $phoneEncoderSeen -or -not $phonePreviewSeen -or
        -not $phoneOutputOpenSeen -or -not $phoneOutputStreamingSeen))) {
        throw 'The OBS synthetic round-trip did not satisfy the source-frame and Android pipeline checks.'
    }
    $success = $true
} finally {
    if ($activityStarted) {
        try { [void](Invoke-Adb @('shell', 'am', 'force-stop', $packageName)) } catch { }
    }
    if ($agent -and -not $agent.HasExited) { Stop-ProcessTree -RootProcessId $agent.Id }

    if ($script:obsSocket -and $script:obsSocket.State -eq [System.Net.WebSockets.WebSocketState]::Open) {
        if ($originalProgramScene) {
            try { [void](Invoke-ObsRequest 'SetCurrentProgramScene' @{ sceneName = $originalProgramScene }) } catch { }
        }
        if ($inputCreated) {
            try { [void](Invoke-ObsRequest 'RemoveInput' @{ inputName = $testInputName }) } catch { }
        }
        if ($sceneCreated) {
            try { [void](Invoke-ObsRequest 'RemoveScene' @{ sceneName = $testSceneName }) } catch { }
        }
        try { [void]$script:obsSocket.CloseAsync([System.Net.WebSockets.WebSocketCloseStatus]::NormalClosure, 'Synthetic test cleanup', [System.Threading.CancellationToken]::None).GetAwaiter().GetResult() } catch { }
    }
    if ($script:obsSocket) { $script:obsSocket.Dispose() }
    if ($obsProcess) {
        $obsProcess.Refresh()
        if (-not $obsProcess.HasExited) {
            [void]$obsProcess.CloseMainWindow()
            if (-not $obsProcess.WaitForExit(10000)) {
                [void]$obsProcess.CloseMainWindow()
                if (-not $obsProcess.WaitForExit(5000)) {
                    & taskkill.exe /PID $obsProcess.Id /T /F 2>$null | Out-Null
                }
            }
        }
    }
    if ($originalWebsocketConfig) { [System.IO.File]::WriteAllBytes($websocketConfigPath, $originalWebsocketConfig) }
    if ($originalSceneCollection) { [System.IO.File]::WriteAllBytes($sceneCollectionPath, $originalSceneCollection) }
}

if ($success) {
    if ($ObsOnly) {
        Write-Host 'OBS synthetic receiver verification passed; Android round-trip was not run.'
    } else {
        Write-Host 'Synthetic PC-to-phone-to-OBS round-trip completed successfully.'
    }
}
