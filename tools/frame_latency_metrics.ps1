function Add-FrameDelayVariation {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [object[]]$Records
    )

    $previousAgeMs = $null
    $variationEwmaMs = $null
    foreach ($record in $Records) {
        $variationMs = $null
        if ($null -ne $previousAgeMs) {
            $variationMs = [Math]::Abs([double]$record.AgeMs - [double]$previousAgeMs)
            if ($null -eq $variationEwmaMs) {
                $variationEwmaMs = $variationMs
            } else {
                $variationEwmaMs += ($variationMs - $variationEwmaMs) / 16.0
            }
        }
        $record | Add-Member -Force -NotePropertyName FrameDelayVariationMs -NotePropertyValue $variationMs
        $record | Add-Member -Force -NotePropertyName FrameDelayVariationEwmaMs -NotePropertyValue $variationEwmaMs
        $previousAgeMs = [double]$record.AgeMs
    }
}

function Get-SrtDiagnosticSamples {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$DiagnosticLog
    )

    $samples = [System.Collections.Generic.List[object]]::new()
    foreach ($event in [regex]::Matches($DiagnosticLog, '(?m)^(?<timestamp>\d+)\s+srt_(?<direction>input|output)_stats\s+(?<fields>[^\r\n]+)$')) {
        $fields = @{}
        foreach ($field in [regex]::Matches($event.Groups['fields'].Value, '(?<key>[a-z_]+)=(?<value>[^\s]+)')) {
            $fields[$field.Groups['key'].Value] = $field.Groups['value'].Value
        }

        $rate = 0.0
        $rtt = 0.0
        $lost = 0L
        $retransmitted = 0L
        $dropped = 0L
        $buffer = 0
        $tsbpdDelay = $null
        $timestamp = 0L
        if (-not [long]::TryParse($event.Groups['timestamp'].Value, [ref]$timestamp) -or
            -not $fields.ContainsKey('rate_mbps') -or
            -not [double]::TryParse($fields['rate_mbps'], [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$rate) -or
            -not [double]::TryParse($fields['rtt_ms'], [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$rtt) -or
            -not [long]::TryParse($fields['lost_packets_total'], [ref]$lost) -or
            -not [long]::TryParse($fields['retransmitted_packets_total'], [ref]$retransmitted) -or
            -not [long]::TryParse($fields['dropped_packets_total'], [ref]$dropped) -or
            -not [int]::TryParse($fields['buffer_ms'], [ref]$buffer)) {
            continue
        }
        if ($fields.ContainsKey('tsbpd_delay_ms')) {
            $parsedTsbpdDelay = 0
            if ([int]::TryParse($fields['tsbpd_delay_ms'], [ref]$parsedTsbpdDelay)) {
                $tsbpdDelay = $parsedTsbpdDelay
            }
        }

        $variation = $null
        if ($fields.ContainsKey('rtt_variation_ewma_ms') -and $fields['rtt_variation_ewma_ms'] -ne 'na') {
            $parsedVariation = 0.0
            if ([double]::TryParse($fields['rtt_variation_ewma_ms'], [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$parsedVariation)) {
                $variation = $parsedVariation
            }
        }

        $samples.Add([pscustomobject]@{
            TimestampMs = $timestamp
            Direction = $event.Groups['direction'].Value
            RateMbps = $rate
            RttMs = $rtt
            RttVariationEwmaMs = $variation
            LostPacketsTotal = $lost
            RetransmittedPacketsTotal = $retransmitted
            DroppedPacketsTotal = $dropped
            BufferMs = $buffer
            TsbpdDelayMs = $tsbpdDelay
        })
    }
    return $samples.ToArray()
}

function Get-FrameLatencyPercentile {
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [double[]]$Values,
        [Parameter(Mandatory = $true)]
        [double]$Percentile
    )

    if (-not $Values.Count) { return $null }
    $sorted = @($Values | Sort-Object)
    $index = [int][Math]::Floor(($sorted.Count - 1) * $Percentile)
    return [double]$sorted[$index]
}

function Get-SrtCounterIncrements {
    param(
        [Parameter(Mandatory = $true)]
        [object[]]$Samples,
        [Parameter(Mandatory = $true)]
        [string]$PropertyName
    )

    $increments = 0L
    $previous = $null
    foreach ($sample in $Samples) {
        $current = [long]$sample.$PropertyName
        if ($null -ne $previous) {
            $increment = if ($current -ge $previous) { $current - $previous } else { $current }
            $increments += $increment
        }
        $previous = $current
    }
    return $increments
}

function Write-SrtDiagnosticSummary {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$Samples,
        [Parameter(Mandatory = $true)]
        [string]$CsvPath
    )

    if (-not $Samples.Count) {
        Write-Host 'No per-direction Android SRT statistics were recorded.'
        return
    }

    $Samples | Sort-Object TimestampMs, Direction | Export-Csv -NoTypeInformation -Delimiter ';' -Encoding UTF8 $CsvPath
    foreach ($direction in @('input', 'output')) {
        $rows = @($Samples | Where-Object { $_.Direction -eq $direction } | Sort-Object TimestampMs)
        if (-not $rows.Count) { continue }

        $rttValues = [double[]]@($rows | ForEach-Object { $_.RttMs })
        $variationValues = [double[]]@($rows | Where-Object { $null -ne $_.RttVariationEwmaMs } | ForEach-Object { [double]$_.RttVariationEwmaMs })
        $bufferValues = [double[]]@($rows | ForEach-Object { [double]$_.BufferMs })
        $tsbpdValues = [double[]]@($rows | Where-Object { $null -ne $_.TsbpdDelayMs } | ForEach-Object { [double]$_.TsbpdDelayMs })
        $rateValues = [double[]]@($rows | ForEach-Object { $_.RateMbps })
        $lossIncrements = Get-SrtCounterIncrements -Samples $rows -PropertyName 'LostPacketsTotal'
        $retransmitIncrements = Get-SrtCounterIncrements -Samples $rows -PropertyName 'RetransmittedPacketsTotal'
        $dropIncrements = Get-SrtCounterIncrements -Samples $rows -PropertyName 'DroppedPacketsTotal'
        $variationSummary = 'unavailable'
        if ($variationValues.Count) {
            $variationSummary = ('{0:F2}/{1:F2}' -f (Get-FrameLatencyPercentile $variationValues 0.50), (Get-FrameLatencyPercentile $variationValues 0.95))
        }
        $bufferSummary = ('{0:F0}/{1:F0}' -f (Get-FrameLatencyPercentile $bufferValues 0.50), (Get-FrameLatencyPercentile $bufferValues 0.95))
        $tsbpdSummary = 'unavailable'
        if ($tsbpdValues.Count) {
            $tsbpdSummary = ('{0:F0}/{1:F0}' -f (Get-FrameLatencyPercentile $tsbpdValues 0.50), (Get-FrameLatencyPercentile $tsbpdValues 0.95))
        }

        $summaryFormat = (
            "Android SRT {0} (n={1}): RTT p50/p95={2:F2}/{3:F2} ms; RTT-sample variation EWMA p50/p95={4} ms; " +
            "socket queue p50/p95={5} ms; TSBPD delay p50/p95={6} ms; rate p50={7:F2} Mb/s; loss/retransmit/drop increments={8}/{9}/{10}. " +
            'The EWMA compares one-second smoothed RTT samples; it is not packet jitter.'
        )
        $summaryValues = @(
            $direction,
            $rows.Count,
            (Get-FrameLatencyPercentile $rttValues 0.50),
            (Get-FrameLatencyPercentile $rttValues 0.95),
            $variationSummary,
            $bufferSummary,
            $tsbpdSummary,
            (Get-FrameLatencyPercentile $rateValues 0.50),
            $lossIncrements,
            $retransmitIncrements,
            $dropIncrements
        )
        Write-Host ($summaryFormat -f $summaryValues)
    }
    Write-Host "Per-direction Android SRT samples: $CsvPath"
}

function New-PersistentAdbClockReader {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Serial
    )

    $adbPath = (Get-Command adb -ErrorAction Stop).Source
    $startInfo = [System.Diagnostics.ProcessStartInfo]::new()
    $startInfo.FileName = $adbPath
    $startInfo.Arguments = "-s `"$Serial`" shell -T"
    $startInfo.UseShellExecute = $false
    $startInfo.CreateNoWindow = $true
    $startInfo.RedirectStandardInput = $true
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $false

    $adbProcess = [System.Diagnostics.Process]::new()
    $adbProcess.StartInfo = $startInfo
    if (-not $adbProcess.Start()) { throw 'Could not start the persistent ADB shell for clock calibration.' }

    $readClock = {
        if ($adbProcess.HasExited) { throw 'The persistent ADB shell exited during clock calibration.' }
        $adbProcess.StandardInput.WriteLine('date +%s%3N')
        $adbProcess.StandardInput.Flush()
        $readLine = $adbProcess.StandardOutput.ReadLineAsync()
        if (-not $readLine.Wait(5000)) { throw 'The persistent ADB shell did not return the Android clock within 5 seconds.' }
        return $readLine.Result
    }.GetNewClosure()

    $closeReader = {
        if (-not $adbProcess.HasExited) {
            try { $adbProcess.StandardInput.WriteLine('exit') } catch { }
            try { $adbProcess.StandardInput.Close() } catch { }
            if (-not $adbProcess.WaitForExit(2000)) {
                try { $adbProcess.Kill() } catch { }
            }
        }
        $adbProcess.Dispose()
    }.GetNewClosure()

    return [pscustomobject]@{ Read = $readClock; Close = $closeReader }
}

function Get-AndroidPcClockCalibration {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Serial,
        [ValidateRange(3, 31)]
        [int]$SampleCount = 7
    )

    if ([string]::IsNullOrWhiteSpace($Serial)) { throw 'An ADB serial is required for Android clock calibration.' }
    $clockReader = New-PersistentAdbClockReader -Serial $Serial
    $samples = [System.Collections.Generic.List[object]]::new()
    try {
        for ($index = 0; $index -lt $SampleCount; $index++) {
            $beforeQpc = [System.Diagnostics.Stopwatch]::GetTimestamp()
            $epochText = (& $clockReader.Read).Trim()
            $afterQpc = [System.Diagnostics.Stopwatch]::GetTimestamp()
            $androidEpochMs = 0L
            if (-not [long]::TryParse($epochText, [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$androidEpochMs)) {
                throw "Android clock command did not return one Unix epoch millisecond value: '$epochText'"
            }

            $roundTripMs = ($afterQpc - $beforeQpc) * 1000.0 / [System.Diagnostics.Stopwatch]::Frequency
            $samples.Add([pscustomobject]@{
                AndroidEpochMs = [double]$androidEpochMs
                PcQpc = ([double]$beforeQpc + [double]$afterQpc) / 2.0
                RoundTripMs = $roundTripMs
                UncertaintyMs = ($roundTripMs / 2.0) + 1.0
            })
        }
    } finally {
        & $clockReader.Close
    }

    $best = $samples | Sort-Object RoundTripMs | Select-Object -First 1
    return [pscustomobject]@{
        AndroidEpochMs = [double]$best.AndroidEpochMs
        PcQpc = [double]$best.PcQpc
        RoundTripMs = [double]$best.RoundTripMs
        UncertaintyMs = [double]$best.UncertaintyMs
        Samples = $samples.Count
    }
}

function Get-AndroidPcClockMapping {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$StartCalibration,
        [Parameter(Mandatory = $true)]
        [pscustomobject]$EndCalibration
    )

    $deltaAndroidMs = [double]$EndCalibration.AndroidEpochMs - [double]$StartCalibration.AndroidEpochMs
    $deltaPcQpc = [double]$EndCalibration.PcQpc - [double]$StartCalibration.PcQpc
    $nominalQpcPerMs = [double][System.Diagnostics.Stopwatch]::Frequency / 1000.0
    if ($deltaAndroidMs -le 0 -or $deltaPcQpc -le 0) {
        return [pscustomobject]@{ IsValid = $false; QpcPerAndroidMs = $nominalQpcPerMs; DriftPpm = $null }
    }

    $qpcPerAndroidMs = $deltaPcQpc / $deltaAndroidMs
    $driftPpm = (($qpcPerAndroidMs / $nominalQpcPerMs) - 1.0) * 1000000.0
    return [pscustomobject]@{
        IsValid = ([Math]::Abs($driftPpm) -le 10000.0)
        QpcPerAndroidMs = $qpcPerAndroidMs
        DriftPpm = $driftPpm
    }
}

function Write-AndroidPcClockCorrelation {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$DiagnosticLog,
        [Parameter(Mandatory = $true)]
        [pscustomobject]$StartCalibration,
        [Parameter(Mandatory = $true)]
        [pscustomobject]$EndCalibration,
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$AgeRecords,
        [Parameter(Mandatory = $true)]
        [string]$CsvPath,
        [double]$NearbyWindowSeconds = 1.0
    )

    $mapping = Get-AndroidPcClockMapping -StartCalibration $StartCalibration -EndCalibration $EndCalibration
    $referenceQpc = [double]$StartCalibration.PcQpc
    $windowQpc = [double]$NearbyWindowSeconds * [System.Diagnostics.Stopwatch]::Frequency
    $rows = [System.Collections.Generic.List[object]]::new()

    foreach ($line in ($DiagnosticLog -split "`r?`n")) {
        $lineMatch = [regex]::Match($line, '^(?<epoch>\d+)\s+(?<payload>.*)$')
        if (-not $lineMatch.Success) { continue }

        $eventName = 'diagnostic_fields'
        $fields = $lineMatch.Groups['payload'].Value
        $namedEventMatch = [regex]::Match($fields, '^(?<event>[A-Za-z0-9_.-]+)(?:\s+(?<fields>.*))?$')
        if ($namedEventMatch.Success) {
            $eventName = $namedEventMatch.Groups['event'].Value
            $fields = $namedEventMatch.Groups['fields'].Value
        }
        $metric = $null
        if ($eventName -eq 'frame_timing') {
            $metric = 'frame_timing'
        } elseif ($eventName -eq 'srt_input_stats' -or $eventName -eq 'srt_output_stats') {
            $metric = $eventName
        } elseif ($eventName -eq 'caller_connected') {
            $metric = 'srt_input_connection'
        } elseif ($eventName -eq 'player_video_frame_metadata') {
            $metric = 'player_video_frame'
        } elseif ($fields -match '(?:^|\s)player_buffered_duration_ms=') {
            $metric = 'player_buffer'
        } else {
            continue
        }

        $androidEpochMs = [double]::Parse($lineMatch.Groups['epoch'].Value, [System.Globalization.CultureInfo]::InvariantCulture)
        $pcQpc = $null
        $clockUncertaintyMs = $null
        $pcElapsedSeconds = $null
        $nearby = @()
        $nearbyP50 = $null
        $nearbyP95 = $null
        if ($mapping.IsValid) {
            $fraction = ($androidEpochMs - [double]$StartCalibration.AndroidEpochMs) /
                ([double]$EndCalibration.AndroidEpochMs - [double]$StartCalibration.AndroidEpochMs)
            $pcQpc = [double]$StartCalibration.PcQpc +
                (($androidEpochMs - [double]$StartCalibration.AndroidEpochMs) * [double]$mapping.QpcPerAndroidMs)
            $clockUncertaintyMs = ([double]$StartCalibration.UncertaintyMs * (1.0 - $fraction)) +
                ([double]$EndCalibration.UncertaintyMs * $fraction) + 1.0
            $pcElapsedSeconds = ($pcQpc - $referenceQpc) / [System.Diagnostics.Stopwatch]::Frequency
            $nearby = @($AgeRecords | Where-Object {
                [Math]::Abs([double]$_.ReturnQpc - $pcQpc) -le $windowQpc
            } | ForEach-Object { [double]$_.AgeMs })
            if ($nearby.Count) {
                $nearbyP50 = Get-FrameLatencyPercentile -Values ([double[]]$nearby) -Percentile 0.50
                $nearbyP95 = Get-FrameLatencyPercentile -Values ([double[]]$nearby) -Percentile 0.95
            }
        }

        $fieldValues = @{}
        foreach ($fieldMatch in [regex]::Matches($fields, '(?<key>[A-Za-z0-9_]+)=(?<value>[^\s]+)')) {
            $fieldValues[$fieldMatch.Groups['key'].Value] = $fieldMatch.Groups['value'].Value
        }
        $formatNumber = { param($value) if ($null -eq $value) { '' } else { ([double]$value).ToString('F3', [System.Globalization.CultureInfo]::InvariantCulture) } }

        $rows.Add([pscustomobject]@{
            Metric = $metric
            AndroidEpochMs = $lineMatch.Groups['epoch'].Value
            AndroidElapsedRealtimeNs = if ($fieldValues.ContainsKey('elapsed_realtime_ns')) { $fieldValues['elapsed_realtime_ns'] } else { '' }
            PcElapsedSeconds = & $formatNumber $pcElapsedSeconds
            ClockUncertaintyMs = & $formatNumber $clockUncertaintyMs
            NearbyWindowSeconds = $NearbyWindowSeconds
            NearbyAgeSampleCount = $nearby.Count
            NearbyAgeP50Ms = & $formatNumber $nearbyP50
            NearbyAgeP95Ms = & $formatNumber $nearbyP95
            PlayerBufferedDurationMs = if ($fieldValues.ContainsKey('player_buffered_duration_ms')) { $fieldValues['player_buffered_duration_ms'] } else { '' }
            PlayerPlaybackSpeed = if ($fieldValues.ContainsKey('player_speed')) { $fieldValues['player_speed'] } else { '' }
            PlayerPresentationTimeUs = if ($fieldValues.ContainsKey('presentation_time_us')) { $fieldValues['presentation_time_us'] } else { '' }
            PlayerReleaseTimeNs = if ($fieldValues.ContainsKey('release_time_ns')) { $fieldValues['release_time_ns'] } else { '' }
            PlayerRenderCallbackElapsedRealtimeNs = if ($fieldValues.ContainsKey('callback_elapsed_realtime_ns')) { $fieldValues['callback_elapsed_realtime_ns'] } else { '' }
            PlayerRenderCallbackNanoTimeNs = if ($fieldValues.ContainsKey('callback_nano_time_ns')) { $fieldValues['callback_nano_time_ns'] } else { '' }
            LoadControlBufferedMs = if ($fieldValues.ContainsKey('load_control_buffered_ms')) { $fieldValues['load_control_buffered_ms'] } else { '' }
            RttMs = if ($fieldValues.ContainsKey('rtt_ms')) { $fieldValues['rtt_ms'] } else { '' }
            RttVariationEwmaMs = if ($fieldValues.ContainsKey('rtt_variation_ewma_ms')) { $fieldValues['rtt_variation_ewma_ms'] } else { '' }
            SocketBufferMs = if ($fieldValues.ContainsKey('buffer_ms')) { $fieldValues['buffer_ms'] } else { '' }
            RequestedSrtLatencyMs = if ($fieldValues.ContainsKey('requested_latency_ms')) { $fieldValues['requested_latency_ms'] } else { '' }
            NegotiatedReceiverLatencyMs = if ($fieldValues.ContainsKey('negotiated_receiver_latency_ms')) { $fieldValues['negotiated_receiver_latency_ms'] } else { '' }
            NegotiatedPeerLatencyMs = if ($fieldValues.ContainsKey('negotiated_peer_latency_ms')) { $fieldValues['negotiated_peer_latency_ms'] } else { '' }
            TsbpdDelayMs = if ($fieldValues.ContainsKey('tsbpd_delay_ms')) { $fieldValues['tsbpd_delay_ms'] } else { '' }
            LostPacketsTotal = if ($fieldValues.ContainsKey('lost_packets_total')) { $fieldValues['lost_packets_total'] } else { '' }
            RetransmittedPacketsTotal = if ($fieldValues.ContainsKey('retransmitted_packets_total')) { $fieldValues['retransmitted_packets_total'] } else { '' }
            DroppedPacketsTotal = if ($fieldValues.ContainsKey('dropped_packets_total')) { $fieldValues['dropped_packets_total'] } else { '' }
            RawFields = $fields
        })
    }

    if ($rows.Count) {
        $rows | Export-Csv -NoTypeInformation -Delimiter ';' -Encoding UTF8 $CsvPath
    } else {
        Set-Content -LiteralPath $CsvPath -Value 'Metric;AndroidEpochMs;AndroidElapsedRealtimeNs;PcElapsedSeconds;ClockUncertaintyMs;NearbyWindowSeconds;NearbyAgeSampleCount;NearbyAgeP50Ms;NearbyAgeP95Ms;PlayerBufferedDurationMs;PlayerPlaybackSpeed;PlayerPresentationTimeUs;PlayerReleaseTimeNs;PlayerRenderCallbackElapsedRealtimeNs;PlayerRenderCallbackNanoTimeNs;LoadControlBufferedMs;RttMs;RttVariationEwmaMs;SocketBufferMs;RequestedSrtLatencyMs;NegotiatedReceiverLatencyMs;NegotiatedPeerLatencyMs;TsbpdDelayMs;LostPacketsTotal;RetransmittedPacketsTotal;DroppedPacketsTotal;RawFields' -Encoding UTF8
    }

    $uncertaintyBoundMs = [Math]::Max([double]$StartCalibration.UncertaintyMs, [double]$EndCalibration.UncertaintyMs) + 1.0
    Write-Host ("Android↔PC clock calibration: start/end best RTT {0:F2}/{1:F2} ms; conservative baseline uncertainty <= {2:F2} ms; measured clock drift {3}; mapping valid={4}." -f `
        $StartCalibration.RoundTripMs, $EndCalibration.RoundTripMs, $uncertaintyBoundMs, $(if ($null -eq $mapping.DriftPpm) { 'unknown' } else { ('{0:F1} ppm' -f $mapping.DriftPpm) }), $mapping.IsValid)
    if (-not $mapping.IsValid) {
        Write-Warning 'Android/PC clock mapping was rejected (non-positive interval or >1% apparent drift); correlated PC times and nearby age percentiles are blank.'
    }
    Write-Host "Android/PC diagnostic correlation: $($rows.Count) rows; nearby returned-frame age window ±${NearbyWindowSeconds}s; $CsvPath"
    return $rows.Count
}
