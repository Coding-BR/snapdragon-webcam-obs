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
    [ValidateRange(0, 119)]
    [int]$InterruptAfterSeconds = 0,
    [ValidateRange(1, 30)]
    [int]$InterruptDurationSeconds = 5,
    [string]$CameraDeviceId,
    [ValidateRange(160, 3840)]
    [int]$CameraWidth = 1280,
    [ValidateRange(120, 2160)]
    [int]$CameraHeight = 720,
    [ValidateRange(1, 60)]
    [int]$CameraFps = 30,
    [ValidateSet('auto', 'libx264', 'h264_amf', 'h264_mf')]
    [string]$VideoEncoder = 'auto',
    [ValidateSet(0, 180)]
    [int]$CameraRotationDegrees = 0,
    [ValidateRange(20, 5000)]
    [int]$LatencyMilliseconds = 30,
    [string]$ObsFfmpegOptions,
    [switch]$ObsHardwareDecode,
    [string]$SyntheticScreenshotPath,
    [ValidateRange(0, 7)]
    [int]$SyntheticScreenshotIndex = 0,
    [switch]$TraceObsProtocol,
    [switch]$MeasureFrameAge,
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
$cameraTest = -not [string]::IsNullOrWhiteSpace($CameraDeviceId)
$script:traceObsProtocol = $TraceObsProtocol
if ($cameraTest -and -not [string]::IsNullOrWhiteSpace($SyntheticScreenshotPath)) {
    throw 'SyntheticScreenshotPath is only allowed for synthetic source frames.'
}
$sourceWidth = if ($cameraTest) { $CameraWidth } else { 1280 }
$sourceHeight = if ($cameraTest) { $CameraHeight } else { 720 }
$sourceFps = if ($cameraTest) { $CameraFps } else { 30 }
$sourceResolution = "${sourceWidth}x${sourceHeight}"
$screenshotWidth = if ($MeasureFrameAge) { 640 } else { $sourceWidth }
$screenshotHeight = if ($MeasureFrameAge) { 360 } else { $sourceHeight }
$screenshotResolution = "${screenshotWidth}x${screenshotHeight}"
$testDirectory = Join-Path $env:TEMP ("snapdragon-obs-roundtrip-" + [guid]::NewGuid().ToString('N'))
$obsStdout = Join-Path $testDirectory 'obs.stdout.log'
$obsStderr = Join-Path $testDirectory 'obs.stderr.log'
$agentStdout = Join-Path $testDirectory 'agent.stdout.log'
$agentStderr = Join-Path $testDirectory 'agent.stderr.log'
$restartedAgentStdout = Join-Path $testDirectory 'agent-restarted.stdout.log'
$restartedAgentStderr = Join-Path $testDirectory 'agent-restarted.stderr.log'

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
        throw 'NX809J is locked. Unlock it manually before starting this OBS test.'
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

function Receive-ObsMessage([int]$TimeoutSeconds = 30, [string]$Context = 'message') {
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
        $message = [System.Text.Encoding]::UTF8.GetString($stream.ToArray()) | ConvertFrom-Json
        if ($script:traceObsProtocol) {
            $requestType = if ($message.d -and $message.d.PSObject.Properties.Match('requestType').Count -gt 0) { [string]$message.d.requestType } else { '' }
            $requestId = if ($message.d -and $message.d.PSObject.Properties.Match('requestId').Count -gt 0) { [string]$message.d.requestId } else { '' }
            $status = if ($message.d -and $message.d.PSObject.Properties.Match('requestStatus').Count -gt 0) { [string]$message.d.requestStatus.code } else { '' }
            Write-Host "OBS WebSocket recv op=$($message.op) request=$requestType id=$requestId status=$status"
        }
        return $message
    } catch {
        if ($_.Exception.InnerException -is [System.OperationCanceledException]) {
            throw "Timed out waiting for OBS WebSocket $Context after $TimeoutSeconds seconds."
        }
        throw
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
    Write-Host 'OBS WebSocket connected; waiting for Hello.'

    $hello = Receive-ObsMessage -Context 'Hello'
    if ($hello.op -ne 0) { throw 'OBS WebSocket did not send a Hello message.' }
    Write-Host 'OBS Hello received; sending authenticated Identify.'
    $identify = @{ rpcVersion = [int]$hello.d.rpcVersion; eventSubscriptions = 0 }
    if ($hello.d.authentication) {
        $saltedSecret = Get-Sha256Base64 ($Password + [string]$hello.d.authentication.salt)
        $identify.authentication = Get-Sha256Base64 ($saltedSecret + [string]$hello.d.authentication.challenge)
    }
    Send-ObsMessage @{ op = 1; d = $identify }
    $identified = Receive-ObsMessage -Context 'Identify response'
    if ($identified.op -ne 2) { throw 'OBS WebSocket authentication or protocol negotiation failed.' }
    Write-Host 'OBS WebSocket Identify accepted.'
}

function Resolve-ObsRecoveryPrompt([int]$ObsProcessId) {
    try { Add-Type -AssemblyName UIAutomationClient -ErrorAction Stop } catch { return $false }
    $root = [System.Windows.Automation.AutomationElement]::RootElement
    $windows = $root.FindAll([System.Windows.Automation.TreeScope]::Children, [System.Windows.Automation.Condition]::TrueCondition)
    foreach ($window in $windows) {
        if ($window.Current.ProcessId -ne $ObsProcessId -or
            $window.Current.ClassName -ne 'QMessageBox' -or
            $window.Current.Name -ne 'Falha detectada no OBS Studio') { continue }
        $controls = $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
        foreach ($control in $controls) {
            if ($control.Current.ControlType -eq [System.Windows.Automation.ControlType]::Button -and
                $control.Current.Name -eq 'Executar no modo normal') {
                $control.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
                Write-Host 'OBS recovery prompt detected; selected the previously authorized normal-mode option.'
                return $true
            }
        }
        throw 'OBS recovery prompt appeared, but its normal-mode button was not found; refusing to select another mode.'
    }
    return $false
}

function Invoke-ObsRequest([string]$RequestType, [hashtable]$RequestData = @{}) {
    $requestId = [guid]::NewGuid().ToString('N')
    if ($script:traceObsProtocol) { Write-Host "OBS WebSocket send request=$RequestType id=$requestId" }
    Send-ObsMessage @{ op = 6; d = @{ requestType = $RequestType; requestId = $requestId; requestData = $RequestData } }
    while ($true) {
        $message = Receive-ObsMessage -Context "response to $RequestType"
        if ($message.op -ne 7 -or $message.d.requestId -ne $requestId) { continue }
        if ($script:traceObsProtocol -and $RequestType -in @('GetVersion','GetCanvasList','GetSceneList','CreateScene')) {
            $responseData = $message.d.responseData
            $responseSummary = switch ($RequestType) {
                'GetVersion' { "obsVersion=$($responseData.obsVersion); websocketVersion=$($responseData.obsWebSocketVersion); rpcVersion=$($responseData.rpcVersion)" }
                'GetCanvasList' { "canvasCount=$(@($responseData.canvases).Count)" }
                'GetSceneList' { "sceneCount=$(@($responseData.scenes).Count); currentScenePresent=$([bool]($responseData.currentProgramSceneUuid -or $responseData.currentProgramSceneName))" }
                'CreateScene' { 'created=true' }
            }
            Write-Host "OBS WebSocket response summary $RequestType $responseSummary"
        }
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

function Get-PngMarkerFrameId([byte[]]$Bytes) {
    $stream = [System.IO.MemoryStream]::new($Bytes)
    $bitmap = $null
    try {
        $bitmap = [System.Drawing.Bitmap]::new($stream)
        if ($bitmap.Width -lt 148 -or $bitmap.Height -lt 64) {
            throw 'OBS screenshot is too small to contain the 16-bit frame marker.'
        }
        $scaleX = $bitmap.Width / 1280.0
        $scaleY = $bitmap.Height / 720.0
        $frameId = 0
        for ($bit = 0; $bit -lt 16; $bit++) {
            $centerX = [int][Math]::Round((39 + (16 * $bit)) * $scaleX)
            $centerY = [int][Math]::Round(112 * $scaleY)
            $whitePixels = 0
            for ($dy = -1; $dy -le 1; $dy++) {
                for ($dx = -1; $dx -le 1; $dx++) {
                    $pixel = $bitmap.GetPixel($centerX + $dx, $centerY + $dy)
                    if ($pixel.R -ge 128 -and $pixel.G -ge 128 -and $pixel.B -ge 128) { $whitePixels++ }
                }
            }
            if ($whitePixels -ge 5) { $frameId = $frameId -bor (1 -shl $bit) }
        }
        return [int]$frameId
    } finally {
        if ($bitmap) { $bitmap.Dispose() }
        $stream.Dispose()
    }
}

function Get-Percentile([double[]]$Values, [double]$Percentile) {
    if (-not $Values.Count) { return $null }
    $sorted = @($Values | Sort-Object)
    $index = [int][Math]::Floor(($sorted.Count - 1) * $Percentile)
    return [double]$sorted[$index]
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
if ($InterruptAfterSeconds -gt 0 -and $ObsOnly) { throw 'Interruption testing requires the full Android round-trip; remove -ObsOnly.' }
if ($cameraTest -and $ObsOnly) { throw 'Camera testing requires the full Android round-trip; remove -ObsOnly.' }
if ($MeasureFrameAge -and -not $cameraTest) { throw '-MeasureFrameAge requires a physical camera selected with -CameraDeviceId.' }
if ($MeasureFrameAge -and $DurationSeconds -lt 45) { throw '-MeasureFrameAge requires at least 45 seconds to collect enough distinct marker samples.' }
if ($MeasureFrameAge -and ($CameraWidth -lt 300 -or $CameraHeight -lt 128)) { throw '-MeasureFrameAge requires a camera mode of at least 300x128 for the marker overlay.' }
if ($MeasureFrameAge -and $InterruptAfterSeconds -gt 0) { throw 'Run marker age measurement without an injected interruption so frame IDs remain unambiguous.' }
if ($MeasureFrameAge) { Add-Type -AssemblyName System.Drawing -ErrorAction Stop }
if ($InterruptAfterSeconds -gt 0 -and ($InterruptAfterSeconds + $InterruptDurationSeconds + 5 -ge $DurationSeconds)) {
    throw 'DurationSeconds must leave at least 5 seconds after the synthetic source interruption.'
}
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
        } else {
            'unknown'
        }
        throw "Install Snapdragon Webcam Lab $($expectedVersionNameMatch.Groups[1].Value) (versionCode $($expectedVersionCodeMatch.Groups[1].Value)) before this test; installed version is $installedVersion."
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
$testCanvasUuid = $null
$originalProgramScene = $null
$originalProgramSceneUuid = $null
$sceneCreated = $false
$inputCreated = $false
$success = $false
$sampleHashes = [System.Collections.Generic.List[string]]::new()
$sampleDimensions = [System.Collections.Generic.List[string]]::new()
$mediaState = 'unavailable'
$activeFps = $null
$phoneDiagnosticsPath = Join-Path $testDirectory 'phone.srt_diagnostics.log'
$previousPhoneDiagnosticsPath = Join-Path $testDirectory 'phone.previous_srt_diagnostics.log'
$phoneDiagnosticsDevicePath = "/data/user/0/$packageName/files/srt_diagnostics.log"

try {
    $temporarySceneCollection = [System.IO.File]::ReadAllText($sceneCollectionPath) | ConvertFrom-Json
    $disabledAudioInputs = @()
    foreach ($audioDeviceName in @('DesktopAudioDevice1', 'DesktopAudioDevice2', 'AuxAudioDevice1', 'AuxAudioDevice2', 'AuxAudioDevice3', 'AuxAudioDevice4')) {
        $audioDeviceProperty = $temporarySceneCollection.PSObject.Properties[$audioDeviceName]
        if ($audioDeviceProperty -and $audioDeviceProperty.Value) {
            $audioDeviceProperty.Value.enabled = $false
            if ($audioDeviceProperty.Value.settings) {
                $deviceIdProperty = $audioDeviceProperty.Value.settings.PSObject.Properties['device_id']
                if ($deviceIdProperty) { $deviceIdProperty.Value = 'disabled' }
                else { $audioDeviceProperty.Value.settings | Add-Member -NotePropertyName device_id -NotePropertyValue 'disabled' }
            }
            $disabledAudioInputs += $audioDeviceName
        }
    }
    foreach ($source in $temporarySceneCollection.sources) {
        if ($source.id -in @('wasapi_input_capture', 'wasapi_output_capture')) {
            if (-not $source.settings) { $source.settings = [pscustomobject]@{} }
            $deviceIdProperty = $source.settings.PSObject.Properties['device_id']
            if ($deviceIdProperty) { $deviceIdProperty.Value = 'disabled' }
            else { $source.settings | Add-Member -NotePropertyName device_id -NotePropertyValue 'disabled' }
            $source.enabled = $false
            $disabledAudioInputs += $source.name
        }
    }
    [System.IO.File]::WriteAllText(
        $sceneCollectionPath,
        ($temporarySceneCollection | ConvertTo-Json -Depth 100),
        [System.Text.UTF8Encoding]::new($false)
    )
    Write-Host "Temporary OBS scene collection disabled global audio inputs: $($disabledAudioInputs -join ', ')"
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
    $recoveryPromptHandled = $false
    for ($attempt = 0; $attempt -lt 60; $attempt++) {
        if (-not $recoveryPromptHandled) { $recoveryPromptHandled = Resolve-ObsRecoveryPrompt -ObsProcessId $obsProcess.Id }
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

    $version = $null
    for ($attempt = 0; $attempt -lt 20; $attempt++) {
        try {
            $version = Invoke-ObsRequest 'GetVersion'
            break
        } catch {
            if ($_.Exception.Message -notmatch 'failed \(207\): OBS is not ready to perform the request' -or $attempt -eq 19) {
                throw
            }
            Start-Sleep -Seconds 1
        }
    }
    if (-not $version) { throw 'OBS did not become ready for WebSocket requests within 20 seconds.' }
    $available = @()
    if ($version.PSObject.Properties.Match('availableRequests').Count -gt 0) {
        $available = @($version.availableRequests)
    }
    foreach ($required in @('CreateScene','CreateInput','GetSourceScreenshot','RemoveInput','RemoveScene','SetCurrentProgramScene','GetCurrentProgramScene','GetSceneCollectionList')) {
        if ($available.Count -gt 0 -and $required -notin $available) { throw "This OBS build does not expose the required request '$required'." }
    }
    $currentProgram = Invoke-ObsRequest 'GetCurrentProgramScene'
    $originalProgramScene = if ($currentProgram.sceneName) { [string]$currentProgram.sceneName } else { [string]$currentProgram.currentProgramSceneName }
    $originalProgramSceneUuid = if ($currentProgram.sceneUuid) { [string]$currentProgram.sceneUuid } else { [string]$currentProgram.currentProgramSceneUuid }
    $collection = Invoke-ObsRequest 'GetSceneCollectionList'
    $savedCollection = [System.IO.File]::ReadAllText($sceneCollectionPath) | ConvertFrom-Json
    if ([string]$collection.currentSceneCollectionName -ne [string]$savedCollection.name) {
        throw 'The currently loaded OBS scene collection differs from the backed-up collection; refusing to continue.'
    }

    if ('GetCanvasList' -in $available) {
        $canvasResponse = Invoke-ObsRequest 'GetCanvasList'
        $canvases = @($canvasResponse.canvases)
        if ($canvases.Count -eq 0) { throw 'OBS returned no canvases; refusing to create a temporary scene.' }
        $currentCanvasMatches = @()
        foreach ($canvas in $canvases) {
            $canvasId = [string]$canvas.canvasUuid
            if ([string]::IsNullOrWhiteSpace($canvasId)) { throw 'OBS returned a canvas without canvasUuid.' }
            $canvasScenes = Invoke-ObsRequest 'GetSceneList' @{ canvasUuid = $canvasId }
            $canvasCurrentUuid = if ($canvasScenes.PSObject.Properties.Match('currentProgramSceneUuid').Count -gt 0) { [string]$canvasScenes.currentProgramSceneUuid } else { '' }
            $canvasCurrentName = if ($canvasScenes.PSObject.Properties.Match('currentProgramSceneName').Count -gt 0) { [string]$canvasScenes.currentProgramSceneName } else { '' }
            if (($originalProgramSceneUuid -and $canvasCurrentUuid -eq $originalProgramSceneUuid) -or
                (-not $originalProgramSceneUuid -and $originalProgramScene -and $canvasCurrentName -eq $originalProgramScene)) {
                $currentCanvasMatches += $canvas
            }
        }
        if ($currentCanvasMatches.Count -eq 1) {
            $testCanvasUuid = [string]$currentCanvasMatches[0].canvasUuid
        } elseif ($canvases.Count -eq 1) {
            $testCanvasUuid = [string]$canvases[0].canvasUuid
        } else {
            throw 'Could not identify the OBS canvas containing the current program scene.'
        }
        Write-Host "OBS test canvas selected explicitly: $testCanvasUuid"
    }

    $suffix = [guid]::NewGuid().ToString('N').Substring(0, 8)
    $sourceLabel = if ($cameraTest) { 'camera' } else { 'synthetic' }
    $testSceneName = "Codex $sourceLabel $suffix"
    $testInputName = "Codex SRT $sourceLabel $suffix"
    $createSceneData = @{ sceneName = $testSceneName }
    if ($testCanvasUuid) { $createSceneData.canvasUuid = $testCanvasUuid }
    [void](Invoke-ObsRequest 'CreateScene' $createSceneData)
    $sceneCreated = $true

    $defaults = Invoke-ObsRequest 'GetInputDefaultSettings' @{ inputKind = 'ffmpeg_source' }
    $inputSettings = @{}
    if ($defaults.PSObject.Properties.Match('defaultInputSettings').Count -gt 0 -and $defaults.defaultInputSettings) {
        foreach ($property in $defaults.defaultInputSettings.PSObject.Properties) {
            $inputSettings[$property.Name] = $property.Value
        }
    }
    $latencyMicroseconds = $LatencyMilliseconds * 1000
    $inputSettings['input'] = "srt://${PcAddress}:${OutputPort}?mode=listener&latency=${latencyMicroseconds}&payload_size=1316&transtype=live&messageapi=1"
    $inputSettings['input_format'] = 'mpegts'
    $inputSettings['is_local_file'] = $false
    $inputSettings['buffering_mb'] = 0
    if (-not [string]::IsNullOrWhiteSpace($ObsFfmpegOptions)) {
        $inputSettings['ffmpeg_options'] = $ObsFfmpegOptions
    }
    if ($ObsHardwareDecode) { $inputSettings['hw_decode'] = $true }
    $createInputData = @{
        sceneName = $testSceneName
        inputName = $testInputName
        inputKind = 'ffmpeg_source'
        inputSettings = $inputSettings
        sceneItemEnabled = $true
    }
    if ($testCanvasUuid) { $createInputData.canvasUuid = $testCanvasUuid }
    [void](Invoke-ObsRequest 'CreateInput' $createInputData)
    $inputCreated = $true
    [void](Invoke-ObsRequest 'SetCurrentProgramScene' @{ sceneName = $testSceneName })

    if ($ObsOnly) {
        $agentArguments = @(
            '-NoProfile', '-File', $agentScript,
            '-Mode', 'synthetic', '-TransportMode', 'caller',
            '-PhoneAddress', $PcAddress, '-Port', "$OutputPort",
            '-VideoEncoder', $VideoEncoder,
            '-LatencyMilliseconds', "$LatencyMilliseconds",
            '-RunDurationSeconds', "$DurationSeconds"
        )
        if ($MeasureFrameAge) { $agentArguments += '-TraceFrames' }
    } else {
        if ($cameraTest) {
            $agentArguments = @(
                '-NoProfile', '-File', $agentScript,
                '-Mode', 'camera', '-DeviceId', $CameraDeviceId,
                '-Width', "$CameraWidth", '-Height', "$CameraHeight", '-Fps', "$CameraFps",
                '-VideoEncoder', $VideoEncoder,
                '-CameraRotationDegrees', "$CameraRotationDegrees",
                '-TransportMode', 'listener', '-BindAddress', $PcAddress, '-Port', "$InputPort",
                '-LatencyMilliseconds', "$LatencyMilliseconds"
            )
        } else {
            $agentArguments = @(
                '-NoProfile', '-File', $agentScript,
                '-Mode', 'synthetic', '-TransportMode', 'listener',
                '-BindAddress', $PcAddress, '-Port', "$InputPort",
                '-VideoEncoder', $VideoEncoder,
                '-LatencyMilliseconds', "$LatencyMilliseconds"
            )
        }
    }
    $agent = Start-Process -FilePath 'powershell.exe' -ArgumentList $agentArguments -WindowStyle Hidden `
        -RedirectStandardOutput $agentStdout -RedirectStandardError $agentStderr -PassThru
    Start-Sleep -Seconds 2
    $agent.Refresh()
    if ($agent.HasExited) { throw "PC synthetic source exited early. Inspect $agentStderr" }

    if (-not $ObsOnly) {
        Assert-PhoneUnlocked
        $previousPhoneDiagnostics = ''
        try {
            $previousPhoneDiagnostics = Invoke-Adb @('shell', 'run-as', $packageName, 'cat', $phoneDiagnosticsDevicePath)
        } catch {
            if ($_.Exception.Message -notmatch 'No such file or directory') { throw }
        }
        [System.IO.File]::WriteAllText($previousPhoneDiagnosticsPath, $previousPhoneDiagnostics, [System.Text.UTF8Encoding]::new($false))
        [void](Invoke-Adb @('shell', 'run-as', $packageName, 'rm', '-f', $phoneDiagnosticsDevicePath))
        $inputUrl = "srt://${PcAddress}:${InputPort}?mode=caller&latency=${latencyMicroseconds}&payload_size=1316&transtype=live&messageapi=1"
        $outputUrl = "srt://${PcAddress}:${OutputPort}?mode=caller&latency=${latencyMicroseconds}&payload_size=1316&transtype=live&messageapi=1"
        Write-Host "Low-latency test profile: SRT ${LatencyMilliseconds} ms per leg; OBS Media Source buffering 0 MB."
        if (-not [string]::IsNullOrWhiteSpace($ObsFfmpegOptions)) { Write-Host "Temporary OBS FFmpeg options: $ObsFfmpegOptions" }
        if ($ObsHardwareDecode) { Write-Host 'Temporary OBS hardware decoding: enabled.' }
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

    if ($MeasureFrameAge) {
        $sampleIntervalSeconds = 0.30
        $sampleCount = [Math]::Max(100, [int][Math]::Floor(($DurationSeconds - 8) / $sampleIntervalSeconds))
        Write-Host "OBS marker-age sampling: target $sampleCount samples, $sampleIntervalSeconds s interval; marker images remain in memory."
    } else {
        $sampleCount = [Math]::Max(4, [Math]::Min(8, [int][Math]::Floor($DurationSeconds / 3)))
        $sampleIntervalSeconds = [Math]::Max(1, [int][Math]::Floor($DurationSeconds / $sampleCount))
    }
    $sampleClock = [System.Diagnostics.Stopwatch]::StartNew()
    $sampleCaptureTimes = [System.Collections.Generic.List[string]]::new()
    $frameMarkerSamples = [System.Collections.Generic.List[object]]::new()
    $seenFrameMarkerIds = [System.Collections.Generic.HashSet[int]]::new()
    $interruptionTriggered = $false
    $interruptionResumed = $false
    $resumeSampleStartIndex = 0
    $interruptionStartedAtSeconds = $null
    $sourceRestartedAtSeconds = $null
    for ($sample = 0; $sample -lt $sampleCount; $sample++) {
        if ($InterruptAfterSeconds -gt 0 -and -not $interruptionTriggered -and
            $sampleClock.Elapsed.TotalSeconds -ge $InterruptAfterSeconds) {
            $interruptionTriggered = $true
            $interruptionStartedAtSeconds = [Math]::Round($sampleClock.Elapsed.TotalSeconds, 1)
            Write-Host "Stopping the PC $sourceLabel source for $InterruptDurationSeconds seconds to trigger Android/OBS recovery."
            Stop-ProcessTree -RootProcessId $agent.Id
            if (-not $agent.WaitForExit(5000)) { throw 'The first PC synthetic agent did not stop cleanly.' }
            Start-Sleep -Seconds $InterruptDurationSeconds
            $agent = Start-Process -FilePath 'powershell.exe' -ArgumentList $agentArguments -WindowStyle Hidden `
                -RedirectStandardOutput $restartedAgentStdout -RedirectStandardError $restartedAgentStderr -PassThru
            Start-Sleep -Seconds 2
            $agent.Refresh()
            if ($agent.HasExited) { throw "Restarted PC synthetic source exited early. Inspect $restartedAgentStderr" }
            $interruptionResumed = $true
            $sourceRestartedAtSeconds = [Math]::Round($sampleClock.Elapsed.TotalSeconds, 1)
            $resumeSampleStartIndex = $sampleHashes.Count
            Write-Host "PC $sourceLabel source restarted; collecting post-recovery OBS frames."
        }
        if ($MeasureFrameAge) { Start-Sleep -Milliseconds ([int]($sampleIntervalSeconds * 1000)) }
        else { Start-Sleep -Seconds $sampleIntervalSeconds }
        $screenshotRequestStartQpc = [System.Diagnostics.Stopwatch]::GetTimestamp()
        $screenshot = Invoke-ObsRequest 'GetSourceScreenshot' @{
            sourceName = $testInputName
            imageFormat = 'png'
            imageWidth = $screenshotWidth
            imageHeight = $screenshotHeight
        }
        $screenshotResponseQpc = [System.Diagnostics.Stopwatch]::GetTimestamp()
        $sampleCaptureTimes.Add([DateTimeOffset]::UtcNow.ToString('O'))
        $imageData = [string]$screenshot.imageData
        $base64 = if ($imageData.Contains(',')) { $imageData.Substring($imageData.IndexOf(',') + 1) } else { $imageData }
        $imageBytes = [Convert]::FromBase64String($base64)
        if ($sample -eq $SyntheticScreenshotIndex -and -not [string]::IsNullOrWhiteSpace($SyntheticScreenshotPath)) {
            $sampleDirectory = Split-Path -Parent $SyntheticScreenshotPath
            if ($sampleDirectory) { [void](New-Item -ItemType Directory -Force -Path $sampleDirectory) }
            [System.IO.File]::WriteAllBytes($SyntheticScreenshotPath, $imageBytes)
        }
        $dimensions = Get-PngDimensions $imageBytes
        [void]$sampleDimensions.Add("$($dimensions[0])x$($dimensions[1])")
        if ($MeasureFrameAge) {
            $frameId = Get-PngMarkerFrameId $imageBytes
            if ($seenFrameMarkerIds.Add($frameId)) {
                $frameMarkerSamples.Add([pscustomobject]@{
                    FrameId = $frameId
                    RequestStartQpc = $screenshotRequestStartQpc
                    ResponseQpc = $screenshotResponseQpc
                })
            }
        }
        $sha = [System.Security.Cryptography.SHA256]::Create()
        try { [void]$sampleHashes.Add(([BitConverter]::ToString($sha.ComputeHash($imageBytes))).Replace('-', '')) } finally { $sha.Dispose() }
    }

    if ('GetStats' -in $available) {
        try { $activeFps = (Invoke-ObsRequest 'GetStats').activeFps } catch { }
    }
    if (-not $ObsOnly) {
        $phoneDiagnostics = Invoke-Adb @('shell', 'run-as', $packageName, 'cat', $phoneDiagnosticsDevicePath)
        [System.IO.File]::WriteAllText($phoneDiagnosticsPath, $phoneDiagnostics, [System.Text.UTF8Encoding]::new($false))
        $phoneInputSizeEventSeen = $phoneDiagnostics -match "input_video_size=$([regex]::Escape($sourceResolution))"
        $phoneDecodedFramesSeen = $phoneDiagnostics -match "player_video_frame_metadata .*width=$sourceWidth height=$sourceHeight"
        $phoneInputSrtStatsSeen = $phoneDiagnostics -match 'srt_input_stats '
        $phoneInputSeen = $phoneInputSizeEventSeen -or ($phoneDecodedFramesSeen -and $phoneInputSrtStatsSeen)
        $phoneEncoderSeen = $phoneDiagnostics -match 'encoder_surface_frame_submitted count=[1-9]\d*'
        $phonePreviewSeen = $phoneDiagnostics -match 'preview_surface_frame_submitted count=[1-9]\d*'
        $phoneOutputOpenEventSeen = $phoneDiagnostics -match 'output_open value=true'
        $phoneOutputStreamingEventSeen = $phoneDiagnostics -match 'output_streaming value=true'
        $phoneOutputSrtStatsSeen = $phoneDiagnostics -match 'srt_output_stats '
        $phoneOutputOpenSeen = $phoneOutputOpenEventSeen -or $phoneOutputSrtStatsSeen
        $phoneOutputStreamingSeen = $phoneOutputStreamingEventSeen -or $phoneOutputSrtStatsSeen
    }
    $uniqueHashes = @($sampleHashes | Select-Object -Unique).Count
    $allTargetDimensions = @($sampleDimensions | Where-Object { $_ -eq $screenshotResolution }).Count -eq $sampleDimensions.Count
    $recoveryHashes = @($sampleHashes | Select-Object -Skip $resumeSampleStartIndex)
    $uniqueRecoveryHashes = @($recoveryHashes | Select-Object -Unique).Count

    Write-Host "OBS Studio $($version.obsVersion); obs-websocket $($version.obsWebSocketVersion)"
    Write-Host "Temporary test scene: $testSceneName"
    Write-Host "OBS media state: $mediaState"
    Write-Host "OBS source screenshots: $($sampleHashes.Count); unique frame hashes: $uniqueHashes"
    Write-Host "OBS source screenshot dimensions: $($sampleDimensions -join ', ')"
    Write-Host "OBS active FPS: $activeFps"
    if (-not $ObsOnly) {
        Write-Host "Android input ${sourceResolution}: $phoneInputSeen"
        Write-Host "Android encoder submissions observed: $phoneEncoderSeen"
        Write-Host "Android preview submissions observed: $phonePreviewSeen"
        Write-Host "Android output opened/streaming: $phoneOutputOpenSeen/$phoneOutputStreamingSeen"
        if ($InterruptAfterSeconds -gt 0) {
            $inputReadyCount = [regex]::Matches($phoneDiagnostics, "input_video_size=$([regex]::Escape($sourceResolution))").Count
            $firstStoppedIndex = $phoneDiagnostics.IndexOf('player_is_playing value=false', [StringComparison]::Ordinal)
            $resumedAfterStop = $false
            $transportFailureAfterStop = $false
            if ($firstStoppedIndex -ge 0) {
                $diagnosticsAfterStop = $phoneDiagnostics.Substring($firstStoppedIndex)
                $resumedAfterStop = $diagnosticsAfterStop.IndexOf('player_is_playing value=true', [StringComparison]::Ordinal) -ge 0
                $transportFailureAfterStop = $diagnosticsAfterStop -match '(read_failed|open_failed|input_reconnect_scheduled)'
            }
            $phoneRecoverySeen = $interruptionTriggered -and $interruptionResumed -and
                $transportFailureAfterStop -and $resumedAfterStop -and
                $recoveryHashes.Count -ge 2 -and $uniqueRecoveryHashes -ge 2
            Write-Host "Injected PC source interruption: $interruptionTriggered; source restarted: $interruptionResumed"
            Write-Host "PC interruption/restart at test seconds: $interruptionStartedAtSeconds/$sourceRestartedAtSeconds"
            Write-Host "Android input size events: $inputReadyCount"
            Write-Host "Android transport failure observed after playback stopped: $transportFailureAfterStop"
            Write-Host "Android playback resumed after stop: $resumedAfterStop"
            Write-Host "OBS post-restart samples/unique frames: $($recoveryHashes.Count)/$uniqueRecoveryHashes"
        }
        Write-Host "Temporary phone diagnostics: $phoneDiagnosticsPath"
    }
    if ($MeasureFrameAge -and $agent -and -not $agent.HasExited) {
        Stop-ProcessTree -RootProcessId $agent.Id
        if (-not $agent.WaitForExit(5000)) { throw 'The camera trace agent did not stop cleanly after marker sampling.' }
    }
    $agentLog = if (Test-Path -LiteralPath $agentStdout) { Get-Content -LiteralPath $agentStdout -Raw } else { '' }
    $frameAgeRecords = [System.Collections.Generic.List[object]]::new()
    $frameAgeLowerMs = [System.Collections.Generic.List[double]]::new()
    $frameAgeUpperMs = [System.Collections.Generic.List[double]]::new()
    $screenshotRpcMs = [System.Collections.Generic.List[double]]::new()
    $traceObservationLagMs = [System.Collections.Generic.List[double]]::new()
    if ($MeasureFrameAge) {
        $sourceEvents = [System.Collections.Generic.Dictionary[int, long]]::new()
        $observedEvents = [System.Collections.Generic.Dictionary[int, long]]::new()
        foreach ($match in [regex]::Matches($agentLog, 'source_frame_qpc=(\d+)\s+trace_observed_qpc=(\d+)\s+frame_id=(\d+)')) {
            $frameId = [int]$match.Groups[3].Value
            $sourceEvents[$frameId] = [long]$match.Groups[1].Value
            $observedEvents[$frameId] = [long]$match.Groups[2].Value
        }
        foreach ($sample in $frameMarkerSamples) {
            if (-not $sourceEvents.ContainsKey([int]$sample.FrameId) -or -not $observedEvents.ContainsKey([int]$sample.FrameId)) { continue }
            $sourceQpc = [long]$sourceEvents[[int]$sample.FrameId]
            if ($sourceQpc -gt [long]$sample.ResponseQpc) { continue }
            $observedQpc = [long]$observedEvents[[int]$sample.FrameId]
            $lowerMs = [Math]::Max(0.0, ([long]$sample.RequestStartQpc - $sourceQpc) * 1000.0 / [System.Diagnostics.Stopwatch]::Frequency)
            $upperMs = ([long]$sample.ResponseQpc - $sourceQpc) * 1000.0 / [System.Diagnostics.Stopwatch]::Frequency
            $rpcMs = ([long]$sample.ResponseQpc - [long]$sample.RequestStartQpc) * 1000.0 / [System.Diagnostics.Stopwatch]::Frequency
            $traceLagMs = ($observedQpc - $sourceQpc) * 1000.0 / [System.Diagnostics.Stopwatch]::Frequency
            $frameAgeLowerMs.Add($lowerMs)
            $frameAgeUpperMs.Add($upperMs)
            $screenshotRpcMs.Add($rpcMs)
            $traceObservationLagMs.Add($traceLagMs)
            $frameAgeRecords.Add([pscustomobject]@{
                FrameId = [int]$sample.FrameId
                SourceQpc = $sourceQpc
                RequestStartQpc = [long]$sample.RequestStartQpc
                ResponseQpc = [long]$sample.ResponseQpc
                LowerBoundMs = $lowerMs
                UpperBoundMs = $upperMs
                ScreenshotRpcMs = $rpcMs
                TraceObservationLagMs = $traceLagMs
            })
        }
        if ($frameAgeRecords.Count -lt 100) {
            throw "OBS marker-age measurement matched only $($frameAgeRecords.Count) distinct frames; at least 100 are required."
        }
        $frameAgeCsvPath = Join-Path $testDirectory 'obs_frame_age_samples.csv'
        $frameAgeRecords | ForEach-Object {
            [pscustomobject]@{
                FrameId = $_.FrameId
                LowerBoundMs = ([double]$_.LowerBoundMs).ToString('F2', [System.Globalization.CultureInfo]::InvariantCulture)
                UpperBoundMs = ([double]$_.UpperBoundMs).ToString('F2', [System.Globalization.CultureInfo]::InvariantCulture)
                ScreenshotRpcMs = ([double]$_.ScreenshotRpcMs).ToString('F2', [System.Globalization.CultureInfo]::InvariantCulture)
                TraceObservationLagMs = ([double]$_.TraceObservationLagMs).ToString('F2', [System.Globalization.CultureInfo]::InvariantCulture)
            }
        } | Export-Csv -NoTypeInformation -Delimiter ';' -Encoding UTF8 $frameAgeCsvPath
        Write-Host "OBS marker IDs sampled/matched: $($frameMarkerSamples.Count)/$($frameAgeRecords.Count) distinct frames"
        Write-Host ("PTS-based frame age at OBS screenshot: request-start p50/p95={0:F1}/{1:F1} ms; response-receipt p50/p95={2:F1}/{3:F1} ms" -f (Get-Percentile $frameAgeLowerMs.ToArray() 0.50), (Get-Percentile $frameAgeLowerMs.ToArray() 0.95), (Get-Percentile $frameAgeUpperMs.ToArray() 0.50), (Get-Percentile $frameAgeUpperMs.ToArray() 0.95))
        Write-Host ("OBS screenshot WebSocket round-trip p50/p95: {0:F1}/{1:F1} ms" -f (Get-Percentile $screenshotRpcMs.ToArray() 0.50), (Get-Percentile $screenshotRpcMs.ToArray() 0.95))
        Write-Host ("FFmpeg trace-observation lag p50/p95: {0:F1}/{1:F1} ms" -f (Get-Percentile $traceObservationLagMs.ToArray() 0.50), (Get-Percentile $traceObservationLagMs.ToArray() 0.95))
        Write-Host "OBS frame-age diagnostic CSV: $frameAgeCsvPath"
    }
    if (-not $cameraTest) {
        $sourceStartMatch = [regex]::Match($agentLog, 'ffmpeg_attempt_start_utc=([^\r\n]+)')
        if ($sourceStartMatch.Success) { Write-Host "Synthetic PC FFmpeg start UTC: $($sourceStartMatch.Groups[1].Value)" }
        if (-not [string]::IsNullOrWhiteSpace($SyntheticScreenshotPath) -and $SyntheticScreenshotIndex -lt $sampleCaptureTimes.Count) {
            Write-Host "Synthetic OBS screenshot UTC: $($sampleCaptureTimes[$SyntheticScreenshotIndex])"
        }
    }
    $cameraCaptureSeen = $cameraTest -and $agentLog -match "Video:.*$([regex]::Escape($sourceResolution)).*$CameraFps fps"
    if ($cameraTest) {
        Write-Host "Physical camera source negotiated $sourceResolution at $CameraFps FPS: $cameraCaptureSeen"
        if ($MeasureFrameAge) {
            Write-Host 'A temporary 16-bit marker was added to physical frames in memory; OBS screenshots were decoded for marker IDs only and no image or recording was saved.'
        } else {
            Write-Host 'Webcam frames were sampled from the OBS source in memory for dimensions and hashes only; no image or recording was saved.'
        }
    } else {
        Write-Host 'No OBS recording or audio capture was started; only synthetic source frames were sampled.'
    }

    if ($sampleHashes.Count -lt 4 -or $uniqueHashes -lt 3 -or -not $allTargetDimensions -or
        (-not $ObsOnly -and (-not $phoneInputSeen -or -not $phoneEncoderSeen -or -not $phonePreviewSeen -or
        -not $phoneOutputOpenSeen -or -not $phoneOutputStreamingSeen)) -or
        ($cameraTest -and -not $cameraCaptureSeen) -or
        ($InterruptAfterSeconds -gt 0 -and -not $phoneRecoverySeen)) {
        throw 'The OBS round-trip did not satisfy the source-frame and Android pipeline checks.'
    }
    $success = $true
} finally {
    if ($activityStarted) {
        try { [void](Invoke-Adb @('shell', 'am', 'force-stop', $packageName)) } catch { }
    }
    try {
        if ($agent -and -not $agent.HasExited) {
            try { Stop-ProcessTree -RootProcessId $agent.Id } catch { }
        }

        if ($script:obsSocket -and $script:obsSocket.State -eq [System.Net.WebSockets.WebSocketState]::Open) {
            if ($originalProgramScene) {
                try { [void](Invoke-ObsRequest 'SetCurrentProgramScene' @{ sceneName = $originalProgramScene }) } catch { }
            }
            if ($inputCreated) {
                try { [void](Invoke-ObsRequest 'RemoveInput' @{ inputName = $testInputName }) } catch { }
            }
            if ($sceneCreated) {
                $removeSceneData = @{ sceneName = $testSceneName }
                if ($testCanvasUuid) { $removeSceneData.canvasUuid = $testCanvasUuid }
                try { [void](Invoke-ObsRequest 'RemoveScene' $removeSceneData) } catch { }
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
                        [void]$obsProcess.WaitForExit(5000)
                    }
                }
                $obsProcess.Refresh()
                if (-not $obsProcess.HasExited) {
                    Stop-Process -Id $obsProcess.Id -Force -ErrorAction SilentlyContinue
                    [void]$obsProcess.WaitForExit(5000)
                    $obsProcess.Refresh()
                }
                if (-not $obsProcess.HasExited) { throw 'OBS did not exit; refusing to report cleanup as complete.' }
            }
        }
    } finally {
        if ($originalWebsocketConfig) { [System.IO.File]::WriteAllBytes($websocketConfigPath, $originalWebsocketConfig) }
        if ($originalSceneCollection) { [System.IO.File]::WriteAllBytes($sceneCollectionPath, $originalSceneCollection) }
    }
}

if ($originalWebsocketConfig -and [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($websocketConfigPath)) -cne [Convert]::ToBase64String($originalWebsocketConfig)) {
    throw 'OBS WebSocket configuration was not restored byte-for-byte.'
}
if ($originalSceneCollection -and [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($sceneCollectionPath)) -cne [Convert]::ToBase64String($originalSceneCollection)) {
    throw 'OBS scene collection was not restored byte-for-byte.'
}
if (Get-Process obs64 -ErrorAction SilentlyContinue) { throw 'OBS is still running after round-trip cleanup.' }

if ($success) {
    if ($ObsOnly) {
        Write-Host 'OBS synthetic receiver verification passed; Android round-trip was not run.'
    } elseif ($InterruptAfterSeconds -gt 0) {
        Write-Host "PC-to-phone-to-OBS $sourceLabel interruption and recovery verification passed."
    } elseif ($cameraTest) {
        Write-Host 'Physical webcam PC-to-phone-to-OBS round-trip completed successfully.'
    } else {
        Write-Host 'Synthetic PC-to-phone-to-OBS round-trip completed successfully.'
    }
}
