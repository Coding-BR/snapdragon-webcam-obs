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
