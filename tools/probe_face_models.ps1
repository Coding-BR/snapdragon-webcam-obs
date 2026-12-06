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

$triggerOutput = & $adbPath @deviceArgs shell am broadcast -n $receiver -a $action 2>&1
if ($LASTEXITCODE -ne 0) {
    throw "Falha ao iniciar a sonda debug. Saída: $($triggerOutput -join ' ')"
}
Write-Host "Sonda sintética iniciada. Aguardando resultado por até $TimeoutSeconds s..."

$deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
do {
    $report = & $adbPath @deviceArgs shell run-as $packageName cat $reportPath 2>$null
    if ($LASTEXITCODE -eq 0) {
        $reportText = $report -join [Environment]::NewLine
        if ($reportText -match "(?m)^status=complete$") {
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
