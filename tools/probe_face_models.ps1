param(
    [string]$Serial,
    [ValidateRange(30, 300)]
    [int]$TimeoutSeconds = 120
)

$ErrorActionPreference = "Stop"
$adbCommand = Get-Command adb -ErrorAction Stop
$adbPath = $adbCommand.Source
$deviceArgs = @()
if (-not [string]::IsNullOrWhiteSpace($Serial)) {
    $deviceArgs += @("-s", $Serial)
}

$deviceState = & $adbPath @deviceArgs get-state 2>&1
if ($LASTEXITCODE -ne 0 -or ($deviceState -join "").Trim() -ne "device") {
    throw "ADB não encontrou um dispositivo pronto. Saída: $($deviceState -join ' ')"
}

$packageName = "com.codingbr.snapdragonweblab"
$receiver = "$packageName/.inference.DebugFaceModelProbeReceiver"
$action = "$packageName.DEBUG_FACE_MODEL_PROBE"
$reportPath = "files/diagnostics/face_model_runtime_probe.txt"

$shellUid = (& $adbPath @deviceArgs shell id -u 2>$null | Select-Object -First 1).Trim()
if ($LASTEXITCODE -ne 0) {
    throw "Não foi possível identificar o UID do shell ADB."
}

$startOutput = & $adbPath @deviceArgs shell am start -n "$packageName/.MainActivity" 2>&1
if ($LASTEXITCODE -ne 0) {
    throw "Não foi possível iniciar a Activity do app. Saída: $($startOutput -join ' ')"
}

# Remove only the previous private probe report so a failed trigger cannot
# accidentally return a stale successful result.
$clearOutput = & $adbPath @deviceArgs shell run-as $packageName rm -f $reportPath 2>&1
if ($LASTEXITCODE -ne 0) {
    throw "Não foi possível limpar o relatório anterior. Saída: $($clearOutput -join ' ')"
}

$broadcast = "am broadcast --receiver-include-background -W -n $receiver -a $action"
if ($shellUid -eq "0") {
    # Some rooted ROMs run adbd as UID 0. The debug receiver requires DUMP,
    # which belongs to Android's shell UID, so drop to UID 2000 for this call.
    $triggerOutput = & $adbPath @deviceArgs shell su 2000 -c $broadcast 2>&1
} else {
    $triggerOutput = & $adbPath @deviceArgs shell am broadcast --receiver-include-background -W -n $receiver -a $action 2>&1
}
if ($LASTEXITCODE -ne 0) {
    throw "Falha ao iniciar a sonda debug. Saída: $($triggerOutput -join ' ')"
}
Write-Host "Sonda sintética iniciada. Aguardando resultado por até $TimeoutSeconds s..."

$deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
do {
    $report = & $adbPath @deviceArgs shell run-as $packageName cat $reportPath 2>$null
    if ($LASTEXITCODE -eq 0) {
        $reportText = $report -join [Environment]::NewLine
        if ($reportText -match "(?m)^status=complete\r?$") {
            Write-Output $reportText
            exit 0
        }
        if ($reportText -match "(?m)^status=failed\b") {
            Write-Output $reportText
            exit 2
        }
    }
    Start-Sleep -Seconds 1
} while ([DateTime]::UtcNow -lt $deadline)

throw "A sonda não concluiu dentro do prazo. Consulte logcat -s FaceModelProbe e verifique o estado do aparelho."
