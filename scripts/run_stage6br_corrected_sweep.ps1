param([Parameter(Mandatory)][string]$Implementation, [ValidateRange(1,8)][int]$Parallel=4)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$implementation=(Resolve-Path -LiteralPath $Implementation).Path
$runner="$PSScriptRoot/run_stage6br_reset_sweep.ps1"
$ancestor=(New-Item -ItemType Directory "$root/build/stage6br/corrected-sweep-$([guid]::NewGuid().ToString('N'))").FullName
Write-Output $ancestor
foreach ($corner in 'max','min') {
    $jobs=@(for ($shard=0; $shard -lt $Parallel; $shard++) {
        Start-Job -ArgumentList $runner,$implementation,$corner,$shard,$Parallel -ScriptBlock {
            param($runner,$implementation,$corner,$shard,$parallel)
            & $runner -Implementation $implementation -Revision corrected -Corner $corner -Shard $shard -Shards $parallel
        }
    })
    $rows=@()
    $failed=$false
    for ($i=0; $i -lt $jobs.Count; $i++) {
        $messages = @(Receive-Job $jobs[$i] -Wait -ErrorAction Continue 2>&1)
        $messages | Out-File "$ancestor/$corner-$i.log"
        $dir=$messages[0].ToString()
        if ($jobs[$i].State -ne 'Completed' -or !(Test-Path -LiteralPath "$dir/results.csv")) { $failed=$true }
        if (Test-Path -LiteralPath "$dir/results.csv") { $rows+=@(Import-Csv "$dir/results.csv") }
    }
    $keys=@($rows | ForEach-Object {"$($_.PhasePs):$($_.AssertionPhasePs)"} | Sort-Object -Unique)
    $expected=@(Import-Csv "$root/reports/stage6br/baseline_reset_phase_sweep.csv")
    if ($failed -or $rows.Count -ne $expected.Count -or $keys.Count -ne $expected.Count) {
        $rows | Export-Csv "$ancestor/$corner-partial.csv" -NoTypeInformation
        throw "Incomplete corrected $corner sweep ($ancestor)"
    }
    $rows | Sort-Object {[int]$_.PhasePs}, {[int]$_.AssertionPhasePs} | Export-Csv "$ancestor/$corner.csv" -NoTypeInformation
}
$results=@(Import-Csv "$ancestor/max.csv") + @(Import-Csv "$ancestor/min.csv")
$results | Export-Csv "$root/reports/stage6br/corrected_reset_phase_sweep.csv" -NoTypeInformation
& python -B "$PSScriptRoot/compare_stage6br_reset_phases.py" "$root/reports/stage6br" $ancestor "$implementation/bridge_top_timesim.sdf"
if ($LASTEXITCODE) { throw 'Corrected phase comparison or timing-check classification failed' }
