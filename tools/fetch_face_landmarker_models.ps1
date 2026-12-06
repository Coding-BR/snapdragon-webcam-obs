[CmdletBinding()]
param(
    [string]$OutputDirectory
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
Add-Type -AssemblyName System.IO.Compression.FileSystem

if ([string]::IsNullOrWhiteSpace($OutputDirectory)) {
    $OutputDirectory = Join-Path $PSScriptRoot '..\models\face_landmarker_float16_1'
}

$bundleUrl = 'https://storage.googleapis.com/mediapipe-models/face_landmarker/face_landmarker/float16/1/face_landmarker.task'
$bundleBytes = 3758596L
$bundleSha256 = '64184e229b263107bc2b804c6625db1341ff2bb731874b0bcc2fe6544e0bc9ff'
$expectedEntries = @(
    [pscustomobject]@{ Name = 'face_detector.tflite'; Bytes = 229746L; Sha256 = 'b4578f35940bf5a1a655214a1cce5cab13eba73c1297cd78e1a04c2380b0152f'; Extract = $true },
    [pscustomobject]@{ Name = 'face_landmarks_detector.tflite'; Bytes = 2553590L; Sha256 = 'c7d54204ce0448474c7f3fa9af494787c0965cbdd6f20fc72867e43046bd43d5'; Extract = $true },
    [pscustomobject]@{ Name = 'face_blendshapes.tflite'; Bytes = 955312L; Sha256 = '4f36dded049db18d76048567439b2a7f58f1daabc00d78bfe8f3ad396a2d2082'; Extract = $true },
    [pscustomobject]@{ Name = 'geometry_pipeline_metadata_landmarks.binarypb'; Bytes = 19376L; Sha256 = 'bdbcda96dfcb7da883da124aaa2c55dee49770d934f0fcc71747f8c21bdc75b4'; Extract = $false }
)

function Get-StreamSha256([System.IO.Stream]$Stream) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        return ([System.BitConverter]::ToString($sha.ComputeHash($Stream))).Replace('-', '').ToLowerInvariant()
    } finally {
        $sha.Dispose()
    }
}

$resolvedOutput = [System.IO.Path]::GetFullPath($OutputDirectory)
$bundlePath = Join-Path ([System.IO.Path]::GetTempPath()) ('face_landmarker_' + [guid]::NewGuid().ToString('N') + '.task')
$archive = $null

try {
    Invoke-WebRequest -Uri $bundleUrl -OutFile $bundlePath -TimeoutSec 120 -UseBasicParsing
    $downloadInfo = Get-Item -LiteralPath $bundlePath
    if ($downloadInfo.Length -ne $bundleBytes) {
        throw "Official bundle size mismatch: expected $bundleBytes, received $($downloadInfo.Length)."
    }
    $actualBundleSha = (Get-FileHash -LiteralPath $bundlePath -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actualBundleSha -ne $bundleSha256) {
        throw "Official bundle SHA-256 mismatch: $actualBundleSha. No model files were copied."
    }

    $archive = [System.IO.Compression.ZipFile]::OpenRead($bundlePath)
    if ($archive.Entries.Count -ne $expectedEntries.Count) {
        throw "Bundle entry count mismatch: expected $($expectedEntries.Count), received $($archive.Entries.Count)."
    }

    $verified = @()
    foreach ($expected in $expectedEntries) {
        $entry = @($archive.Entries | Where-Object { $_.FullName -ceq $expected.Name })
        if ($entry.Count -ne 1) { throw "Expected one archive member named '$($expected.Name)'." }
        $entry = $entry[0]
        if ($entry.Length -ne $expected.Bytes) {
            throw "Member size mismatch for '$($expected.Name)': expected $($expected.Bytes), received $($entry.Length)."
        }
        $entryStream = $entry.Open()
        try { $actualSha = Get-StreamSha256 $entryStream } finally { $entryStream.Dispose() }
        if ($actualSha -ne $expected.Sha256) {
            throw "Member SHA-256 mismatch for '$($expected.Name)': $actualSha. No model files were copied."
        }
        $verified += [pscustomobject]@{
            Name = $expected.Name
            Bytes = $expected.Bytes
            Sha256 = $expected.Sha256
            Extracted = [bool]$expected.Extract
        }
    }

    foreach ($expected in ($expectedEntries | Where-Object Extract)) {
        $destination = Join-Path $resolvedOutput $expected.Name
        if (Test-Path -LiteralPath $destination -PathType Leaf) {
            $existingSha = (Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash.ToLowerInvariant()
            if ($existingSha -ne $expected.Sha256) {
                throw "Refusing to overwrite existing file with different content: $destination"
            }
        }
    }

    [void][System.IO.Directory]::CreateDirectory($resolvedOutput)
    foreach ($expected in ($expectedEntries | Where-Object Extract)) {
        $destination = Join-Path $resolvedOutput $expected.Name
        if (Test-Path -LiteralPath $destination -PathType Leaf) { continue }
        $entry = $archive.GetEntry($expected.Name)
        $source = $entry.Open()
        $target = [System.IO.File]::Open($destination, [System.IO.FileMode]::CreateNew, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
        try { $source.CopyTo($target) } finally { $target.Dispose(); $source.Dispose() }
    }

    $manifest = [ordered]@{
        sourceUrl = $bundleUrl
        bundleBytes = $bundleBytes
        bundleSha256 = $bundleSha256
        license = 'Apache-2.0; see MODEL_NOTICES.md and LICENSE-2.0.txt'
        files = @($verified | Where-Object Extracted | ForEach-Object {
            [ordered]@{ name = $_.Name; bytes = $_.Bytes; sha256 = $_.Sha256 }
        })
    } | ConvertTo-Json -Depth 5
    $manifestPath = Join-Path $resolvedOutput 'model_manifest.json'
    if (Test-Path -LiteralPath $manifestPath -PathType Leaf) {
        if ((Get-Content -LiteralPath $manifestPath -Raw) -ne ($manifest + "`r`n")) {
            throw "Refusing to overwrite existing manifest with different content: $manifestPath"
        }
    } else {
        [System.IO.File]::WriteAllText($manifestPath, $manifest + "`r`n", (New-Object System.Text.UTF8Encoding($false)))
    }

    Write-Output "Verified official bundle SHA-256: $actualBundleSha"
    Write-Output "Model assets ready at: $resolvedOutput"
    $verified | Format-Table Name, Bytes, Sha256, Extracted -AutoSize
} finally {
    if ($archive) { $archive.Dispose() }
    if (Test-Path -LiteralPath $bundlePath -PathType Leaf) { Remove-Item -LiteralPath $bundlePath -Force }
}
