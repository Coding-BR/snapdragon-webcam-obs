[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$PcAddress,
    [string]$Serial,
    [ValidateRange(1, 65535)]
    [int]$InputPort = 39712,
    [ValidateRange(1, 65535)]
    [int]$OutputPort = 39713,
    [ValidateRange(5, 120)]
    [int]$DurationSeconds = 18,
    [ValidateRange(20, 5000)]
    [int]$LatencyMilliseconds = 30,
    [switch]$TraceTimestamps,
    [string]$FfmpegPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$packageName = 'com.codingbr.snapdragonweblab'
$activityName = "$packageName/.MainActivity"
$debugAction = "$packageName.DEBUG_CONNECT"
$inputExtra = 'debug_input_endpoint'
$outputExtra = 'debug_output_endpoint'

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
    $output = & adb @adbArguments 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "ADB failed ($LASTEXITCODE): $($output -join "`n")"
    }
    return ($output | ForEach-Object { $_.ToString() }) -join "`n"
}

function Assert-PhoneUnlocked {
    $windowState = Invoke-Adb @('shell', 'dumpsys', 'window')
    if ($windowState -match 'mDreamingLockscreen=true|mShowingLockscreen=true') {
        throw 'NX809J is locked. Unlock it manually, open Snapdragon Webcam Lab, and rerun this synthetic test.'
    }
    if ($windowState -notmatch 'mDreamingLockscreen=false|mShowingLockscreen=false') {
        throw 'Could not verify that NX809J is unlocked; refusing to start the Activity.'
    }
}

function Stop-ProcessTree([int]$RootProcessId) {
    $childProcesses = @(Get-CimInstance Win32_Process -Filter "ParentProcessId = $RootProcessId" -ErrorAction SilentlyContinue)
    Stop-Process -Id $RootProcessId -Force -ErrorAction SilentlyContinue
    foreach ($child in $childProcesses) {
        if ($child.Name -ieq 'ffmpeg.exe') {
            Stop-Process -Id $child.ProcessId -Force -ErrorAction SilentlyContinue
        }
    }
}

if (-not (Test-PrivateIPv4 $PcAddress)) {
    throw 'PcAddress must be the PC RFC1918 IPv4 address reachable by the phone.'
}
if ($InputPort -eq $OutputPort) { throw 'InputPort and OutputPort must be different.' }
if (-not (Get-Command adb -ErrorAction SilentlyContinue)) { throw 'ADB was not found in PATH.' }
if (-not $FfmpegPath) {
    $ffmpegCommand = Get-Command ffmpeg -ErrorAction SilentlyContinue
    if ($ffmpegCommand) { $FfmpegPath = $ffmpegCommand.Source }
}
if (-not $FfmpegPath -or -not (Test-Path -LiteralPath $FfmpegPath -PathType Leaf)) {
    throw 'FFmpeg was not found. Install a build with SRT and H.264 support or pass -FfmpegPath.'
}

$devicesOutput = & adb devices
if ($LASTEXITCODE -ne 0) { throw 'Could not list ADB devices.' }
$connectedSerials = @($devicesOutput | Where-Object { $_ -match '^\S+\s+device$' } | ForEach-Object { ($_ -split '\s+')[0] })
if (-not $Serial) {
    if ($connectedSerials.Count -ne 1) {
        throw "Connect exactly one authorized device or pass -Serial. Found $($connectedSerials.Count)."
    }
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
if (-not $expectedVersionNameMatch.Success -or -not $expectedVersionCodeMatch.Success -or
    -not $installedVersionNameMatch.Success -or -not $installedVersionCodeMatch.Success -or
    $installedVersionNameMatch.Groups[1].Value -ne $expectedVersionNameMatch.Groups[1].Value -or
    $installedVersionCodeMatch.Groups[1].Value -ne $expectedVersionCodeMatch.Groups[1].Value) {
    throw "Install Snapdragon Webcam Lab $($expectedVersionNameMatch.Groups[1].Value) (versionCode $($expectedVersionCodeMatch.Groups[1].Value)) before this test."
}
[void](Invoke-Adb @('shell', 'run-as', $packageName, 'id'))
[void](Invoke-Adb @('shell', 'run-as', $packageName, 'rm', '-f', 'files/srt_diagnostics.log'))

$testDirectory = Join-Path $env:TEMP ("snapdragon-roundtrip-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $testDirectory | Out-Null
$agentScript = Join-Path $PSScriptRoot 'pc_agent.ps1'
$latencyMicroseconds = $LatencyMilliseconds * 1000
$receiverUrl = "srt://${PcAddress}:${OutputPort}?mode=listener&latency=${latencyMicroseconds}&payload_size=1316&transtype=live&messageapi=1"
$inputUrl = "srt://${PcAddress}:${InputPort}?mode=caller&latency=${latencyMicroseconds}&payload_size=1316&transtype=live&messageapi=1"
$outputUrl = "srt://${PcAddress}:${OutputPort}?mode=caller&latency=${latencyMicroseconds}&payload_size=1316&transtype=live&messageapi=1"
$receiverStdout = Join-Path $testDirectory 'return.stdout.log'
$receiverStderr = Join-Path $testDirectory 'return.stderr.log'
$agentStdout = Join-Path $testDirectory 'agent.stdout.log'
$agentStderr = Join-Path $testDirectory 'agent.stderr.log'
$diagnosticsPath = Join-Path $testDirectory 'phone.srt_diagnostics.log'
$receiver = $null
$agent = $null
$activityStarted = $false
$success = $false

try {
    Write-Host "Local synthetic-only test; no webcam or phone screen capture. Logs: $testDirectory"
    $receiverArguments = @('-hide_banner', '-loglevel', 'info', '-i', $receiverUrl)
    if ($TraceTimestamps) { $receiverArguments += @('-vf', 'showinfo') }
    $receiverArguments += @('-t', "$DurationSeconds", '-an', '-f', 'null', 'NUL')
    $receiver = Start-Process -FilePath $FfmpegPath -ArgumentList $receiverArguments -WindowStyle Hidden `
        -RedirectStandardOutput $receiverStdout -RedirectStandardError $receiverStderr -PassThru
    Start-Sleep -Seconds 2
    $receiver.Refresh()
    if ($receiver.HasExited) { throw "FFmpeg return listener exited early. See $receiverStderr" }

    $agentArguments = @(
        '-NoProfile', '-File', $agentScript,
        '-Mode', 'synthetic', '-TransportMode', 'listener',
        '-BindAddress', $PcAddress, '-Port', "$InputPort",
        '-LatencyMilliseconds', "$LatencyMilliseconds"
    )
    $agent = Start-Process -FilePath 'powershell.exe' -ArgumentList $agentArguments -WindowStyle Hidden `
        -RedirectStandardOutput $agentStdout -RedirectStandardError $agentStderr -PassThru
    Start-Sleep -Seconds 2
    $agent.Refresh()
    if ($agent.HasExited) { throw "PC synthetic source exited early. See $agentStderr" }

    Assert-PhoneUnlocked
    $remoteCommand = "am start -n $activityName -a $debugAction --es $inputExtra '$inputUrl' --es $outputExtra '$outputUrl'"
    [void](Invoke-Adb @('shell', $remoteCommand))
    $activityStarted = $true

    $waitMilliseconds = ($DurationSeconds + 30) * 1000
    if (-not $receiver.WaitForExit($waitMilliseconds)) {
        throw "Return receiver did not finish within $($DurationSeconds + 30) seconds."
    }
    $receiver.Refresh()
    Start-Sleep -Seconds 1

    $phoneDiagnostics = Invoke-Adb @('shell', 'run-as', $packageName, 'cat', 'files/srt_diagnostics.log')
    Set-Content -LiteralPath $diagnosticsPath -Value $phoneDiagnostics -Encoding UTF8
    $returnLog = Get-Content -LiteralPath $receiverStderr -Raw
    $receiverExitCode = $receiver.ExitCode
    $receiverFinalStatsSeen = $returnLog -match '(?im)^\s*frame=\s*\d+.*\bLsize='
    $timestampWarningSeen = $returnLog -match '(?i)non monotonically increasing dts|non-monotonic dts'
    $receiverFatalErrorSeen = $returnLog -match '(?im)(Conversion failed|Error while decoding|Error writing|Could not write|Failed to open|I/O error|non monotonically increasing dts|non-monotonic dts)'
    if (-not $receiver.HasExited) {
        throw "FFmpeg return receiver did not exit after its duration; inspect $receiverStderr."
    }
    if ($null -ne $receiverExitCode -and $receiverExitCode -ne 0) {
        throw "FFmpeg return receiver failed with exit code $receiverExitCode. See $receiverStderr"
    }
    if (-not $receiverFinalStatsSeen -or $receiverFatalErrorSeen) {
        throw "FFmpeg return receiver did not produce a clean final decode summary. See $receiverStderr"
    }
    if ($null -eq $receiverExitCode) {
        Write-Warning 'Windows did not expose the FFmpeg exit code; process exit and clean final decode statistics are used for receiver validation.'
    }
    $showInfoMatches = [regex]::Matches($returnLog, '\bn:\s*(?<frame>\d+)\s+pts:\s*(?<pts>-?\d+)\s+pts_time:')
    $nonMonotonicPtsCount = 0
    $previousPts = $null
    foreach ($match in $showInfoMatches) {
        $currentPts = [long]$match.Groups['pts'].Value
        if ($null -ne $previousPts -and $currentPts -le $previousPts) { $nonMonotonicPtsCount++ }
        $previousPts = $currentPts
    }
    $inputOpenSeen = $phoneDiagnostics -match "open_begin mode=caller .*port=$InputPort"
    $inputVideoSeen = $phoneDiagnostics -match 'input_video_size=\d+x\d+'
    $encoderSurfaceSeen = $phoneDiagnostics -match 'encoder_surface_frame_submitted count=[1-9]\d*'
    $inputSrtStatsSeen = $phoneDiagnostics -match 'srt_input_stats rate_mbps='
    $outputSrtStatsSeen = $phoneDiagnostics -match 'srt_output_stats rate_mbps='
    $nonMonotonicFrameDrops = [regex]::Matches($phoneDiagnostics, 'non_monotonic_decoder_pts .*encoder_frame_skipped=true').Count
    $timingSeen = $phoneDiagnostics -match 'frame_timing .*texture_update_samples=\d+'
    $resourceLines = @($phoneDiagnostics -split "`r?`n" | Where-Object { $_ -match '\bruntime_resources\b' })
    $resourceValuesSeen = $false
    foreach ($resourceLine in $resourceLines) {
        if ($resourceLine -match '\bcpu_device_capacity_pct=(?<cpu>na|\d+(?:\.\d+)?)\s+processor_count=(?<processors>\d+)\s+app_pss_mib=(?<pss>na|\d+(?:\.\d+)?)\s+ram_available_mib=(?<available>na|\d+(?:\.\d+)?)\s+ram_total_mib=(?<total>na|\d+(?:\.\d+)?)\s+low_memory=(?:true|false|na)\s+thermal=\S+') {
            if ($Matches.cpu -ne 'na' -and $Matches.pss -ne 'na' -and
                $Matches.available -ne 'na' -and $Matches.total -ne 'na' -and
                [int]$Matches.processors -gt 0) {
                $resourceValuesSeen = $true
            }
        }
    }
    $frameMatches = [regex]::Matches($returnLog, 'frame=\s*(\d+)')
    $returnedFrames = if ($frameMatches.Count) { [int]$frameMatches[$frameMatches.Count - 1].Groups[1].Value } else { 0 }
    $returnH264Seen = $returnLog -match '(?im)Video:\s*h264\b'
    $returnResolutionSeen = $returnLog -match '(?im)Video:.*\b1280x720\b'

    Write-Host "Phone input caller connected: $inputOpenSeen"
    Write-Host "Phone decoded video dimensions: $inputVideoSeen"
    Write-Host "Frames submitted to Android encoder surface: $encoderSurfaceSeen"
    Write-Host "Native SRT receive statistics logged: $inputSrtStatsSeen"
    Write-Host "Native SRT send statistics logged: $outputSrtStatsSeen"
    Write-Host "Non-monotonic decoder PTS frames skipped before encoder: $nonMonotonicFrameDrops"
    Write-Host "Local EGL timing sample logged: $timingSeen"
    Write-Host "Runtime resource samples logged: $($resourceLines.Count)"
    Write-Host "Runtime CPU and memory values available: $resourceValuesSeen"
    Write-Host "PC received H.264 1280x720: $($returnH264Seen -and $returnResolutionSeen)"
    Write-Host "FFmpeg non-monotonic DTS warning: $timestampWarningSeen"
    if ($TraceTimestamps) { Write-Host "FFmpeg showinfo PTS samples: $($showInfoMatches.Count); non-monotonic samples: $nonMonotonicPtsCount" }
    Write-Host "Frames received by PC return listener: $returnedFrames"
    Write-Host "Phone diagnostics: $diagnosticsPath"
    Write-Host "FFmpeg return log: $receiverStderr"
    if (-not $inputOpenSeen -or -not $inputVideoSeen -or -not $encoderSurfaceSeen -or
        -not $inputSrtStatsSeen -or -not $outputSrtStatsSeen -or
        $nonMonotonicFrameDrops -gt 0 -or -not $timingSeen -or
        $resourceLines.Count -lt 2 -or -not $resourceValuesSeen -or
        -not $returnH264Seen -or -not $returnResolutionSeen -or $returnedFrames -le 0 -or
        $timestampWarningSeen -or ($TraceTimestamps -and ($showInfoMatches.Count -eq 0 -or $nonMonotonicPtsCount -gt 0))) {
        throw 'The synthetic round-trip or runtime diagnostics did not meet all evidence checks; inspect the local logs before retrying.'
    }
    $success = $true
} finally {
    if ($activityStarted) {
        try { [void](Invoke-Adb @('shell', 'am', 'force-stop', $packageName)) } catch { }
    }
    if ($receiver -and -not $receiver.HasExited) {
        Stop-Process -Id $receiver.Id -Force -ErrorAction SilentlyContinue
    }
    if ($agent -and -not $agent.HasExited) {
        Stop-ProcessTree -RootProcessId $agent.Id
    }
}

if ($success) { Write-Host 'Synthetic round-trip completed successfully.' }
