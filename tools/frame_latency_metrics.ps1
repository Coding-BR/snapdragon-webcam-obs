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
        })
    }
    return $samples.ToArray()
}

function Get-FrameLatencyPercentile {
    param(
        [Parameter(Mandatory = $true)]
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
        $rateValues = [double[]]@($rows | ForEach-Object { $_.RateMbps })
        $lossIncrements = Get-SrtCounterIncrements -Samples $rows -PropertyName 'LostPacketsTotal'
        $retransmitIncrements = Get-SrtCounterIncrements -Samples $rows -PropertyName 'RetransmittedPacketsTotal'
        $dropIncrements = Get-SrtCounterIncrements -Samples $rows -PropertyName 'DroppedPacketsTotal'

        $summaryFormat = (
            "Android SRT {0} (n={1}): RTT p50/p95={2:F2}/{3:F2} ms; RTT-sample variation EWMA p50/p95={4:F2}/{5:F2} ms; " +
            "socket queue p50/p95={6:F0}/{7:F0} ms; rate p50={8:F2} Mb/s; loss/retransmit/drop increments={9}/{10}/{11}. " +
            'The EWMA compares one-second smoothed RTT samples; it is not packet jitter.'
        )
        $summaryValues = @(
            $direction,
            $rows.Count,
            (Get-FrameLatencyPercentile $rttValues 0.50),
            (Get-FrameLatencyPercentile $rttValues 0.95),
            (Get-FrameLatencyPercentile $variationValues 0.50),
            (Get-FrameLatencyPercentile $variationValues 0.95),
            (Get-FrameLatencyPercentile $bufferValues 0.50),
            (Get-FrameLatencyPercentile $bufferValues 0.95),
            (Get-FrameLatencyPercentile $rateValues 0.50),
            $lossIncrements,
            $retransmitIncrements,
            $dropIncrements
        )
        Write-Host ($summaryFormat -f $summaryValues)
    }
    Write-Host "Per-direction Android SRT samples: $CsvPath"
}
