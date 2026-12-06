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
    [ValidateSet(0, 180)]
    [int]$CameraRotationDegrees = 0,
    [ValidateRange(20, 5000)]
    [int]$LatencyMilliseconds = 30,
    [string]$FfmpegPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$packageName = 'com.codingbr.snapdragonweblab'
$activityName = "$packageName/.MainActivity"
$debugAction = "$packageName.DEBUG_CONNECT"
$inputExtra = 'debug_input_endpoint'
$outputExtra = 'debug_output_endpoint'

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
if ($packageInfo -notmatch 'versionName=0\.9\.6' -or $packageInfo -notmatch 'versionCode=24') {
    throw 'Install Snapdragon Webcam Lab 0.9.6 before this test.'
}
[void](Invoke-Adb @('shell', 'run-as', $packageName, 'id'))
[void](Invoke-Adb @('shell', 'run-as', $packageName, 'rm', '-f', 'files/srt_diagnostics.log'))

$testDirectory = Join-Path $env:TEMP ("snapdragon-physical-camera-" + [guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $testDirectory)
$receiverStdout = Join-Path $testDirectory 'receiver.stdout.log'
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
$activityStarted = $false

try {
    Write-Host "Physical webcam round-trip; webcam stays connected to PC; video/audio are discarded; logs: $testDirectory"
    Write-Host "Camera ID: $DeviceId; requested mode ${Width}x${Height}@${Fps}; PC-side rotation ${CameraRotationDegrees} degrees; SRT ${LatencyMilliseconds} ms per leg."

    $receiverInfo = [System.Diagnostics.ProcessStartInfo]::new()
    $receiverInfo.FileName = $FfmpegPath
    $receiverInfo.UseShellExecute = $false
    $receiverInfo.CreateNoWindow = $true
    $receiverInfo.RedirectStandardOutput = $true
    $receiverInfo.RedirectStandardError = $true
    foreach ($argument in @(
        '-hide_banner', '-nostats', '-loglevel', 'info', '-i', $receiverUrl,
        '-map', '0:v:0', '-vf', 'showinfo', '-an', '-f', 'null', 'NUL'
    )) { $receiverInfo.ArgumentList.Add($argument) }
    $receiver = [System.Diagnostics.Process]::new()
    $receiver.StartInfo = $receiverInfo
    if (-not $receiver.Start()) { throw 'Could not start the local SRT return receiver.' }
    $receiverStdoutTask = $receiver.StandardOutput.ReadToEndAsync()
    $receiverStderrTask = $receiver.StandardError.ReadToEndAsync()
    Start-Sleep -Milliseconds 700
    if ($receiver.HasExited) { throw 'The local SRT return receiver exited before the test started.' }

    $agentScript = Join-Path $PSScriptRoot 'pc_agent.ps1'
    $agentArguments = @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $agentScript,
        '-Mode', 'camera', '-TransportMode', 'listener', '-BindAddress', $PcAddress,
        '-Port', "$InputPort", '-DeviceId', $DeviceId, '-Width', "$Width", '-Height', "$Height",
        '-Fps', "$Fps", '-CameraRotationDegrees', "$CameraRotationDegrees",
        '-LatencyMilliseconds', "$LatencyMilliseconds", '-RunDurationSeconds', "$($DurationSeconds + 5)",
        '-ReconnectAttempts', '0'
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

    $remoteCommand = "am start -n $activityName -a $debugAction --es $inputExtra '$inputUrl' --es $outputExtra '$outputUrl'"
    [void](Invoke-Adb @('shell', $remoteCommand))
    $activityStarted = $true
    Start-Sleep -Seconds $DurationSeconds

    $phoneLog = Invoke-Adb @('shell', 'run-as', $packageName, 'cat', 'files/srt_diagnostics.log')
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
    $receiverLog = $receiverStderrTask.GetAwaiter().GetResult()
    $receiverOut = $receiverStdoutTask.GetAwaiter().GetResult()
    Set-Content -LiteralPath $receiverStderr -Value $receiverLog -Encoding UTF8
    Set-Content -LiteralPath $receiverStdout -Value $receiverOut -Encoding UTF8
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

    Write-Host "Android input decoded at ${Width}x${Height}: $phoneHasInputResolution"
    Write-Host "Phone output opened/streaming: $phoneOutputOpen/$phoneOutputStreaming"
    Write-Host "Phone encoder progress samples: $($phoneEncoderFrames.Count)"
    Write-Host ("Receiver decoded frames (memory only): {0} over {1:F2} media seconds (~{2:F2} FPS)" -f $decodedFrames.Count, $mediaSpanSeconds, $receivedFps)
    Write-Host "Receiver saw H.264 at requested resolution: $($receivedVideo -and $receivedResolution)"
    Write-Host "Initial PC-listener connect retries: $inputConnectRetries; player/output fatal diagnostics: $playerErrors; FFmpeg fatal errors: $fatalReceiver"
    Write-Host "Logs (diagnostics only, no image/audio): $testDirectory"

    if (-not $phoneHasInputResolution -or -not $phoneOutputOpen -or -not $phoneOutputStreaming -or
        $phoneEncoderFrames.Count -eq 0 -or $decodedFrames.Count -lt ($DurationSeconds * [Math]::Max(1, [int]($Fps * 0.5))) -or
        $receivedFps -lt ($Fps * 0.8) -or
        -not $receivedVideo -or -not $receivedResolution -or $playerErrors -gt 0 -or $fatalReceiver) {
        throw 'The physical camera did not complete a clean PC → NX809J → PC round-trip. Inspect the local diagnostic logs.'
    }
    Write-Host 'Physical camera round-trip passed; no media file was created.'
} finally {
    if ($activityStarted) { try { [void](Invoke-Adb @('shell', 'am', 'force-stop', $packageName)) } catch { } }
    Stop-ProcessTree $agent
    Stop-ProcessTree $receiver
}
