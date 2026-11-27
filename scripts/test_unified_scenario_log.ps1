$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/check_unified_scenario_log.ps1"
$scenarios = 'smoke','exhaustive','matrix','burst','fifo','modes','arbitration','errors','reset','maximum','random','performance'
$lines = @(
    foreach ($case in $scenarios) {
        $seeds = if ($case -eq 'random') { 1,7,42,123,2026 } else { 1 }
        foreach ($seed in $seeds) {
            "UNIFIED_BEGIN,$case,$seed"
            "INTEGRATION_RESULT $case seed=$seed checks=100 failures=0 delivered=6"
        }
    }
    'UNIFIED_PASS'
    '$finish called at time : 1 ns'
    'EXIT_CODE=0'
)
$fixture = $lines -join "`n"
if (@(Read-UnifiedScenarioLog $fixture).Count -ne 16) { throw 'Positive fixture failed' }
Write-Output 'PASS positive scenario fixture'
$cases = @{
    'completion marker' = $fixture -replace '(?m)^\$finish.*$', ''
    'scenario result' = $fixture -replace '(?m)^INTEGRATION_RESULT smoke.*$', ''
    'scoreboard error' = $fixture.Replace('failures=0','failures=1')
    'assertion failure' = $fixture + "`nASSERT_FAIL R_LOCK"
    'timeout' = $fixture.Replace('EXIT_CODE=0','EXIT_CODE=TIMEOUT')
}
foreach ($test in ($cases.Keys | Sort-Object)) {
    try {
        $null = Read-UnifiedScenarioLog $cases[$test]
    } catch {
        if ($_.Exception.Message -notmatch 'Incomplete or failed unified simulation|Missing or unexpected scenario verdict') { throw }
        Write-Output "PASS rejected $test"
        continue
    }
    throw "Fixture unexpectedly accepted $test"
}

$native = "Code Coverage Report Generation done`nEXIT_CODE=0"
Assert-UnifiedNativeReportLog $native
Write-Output 'PASS native report marker fixture'
foreach ($case in @(
    @('license rejection despite exit zero', ("license reporting required`n" + $native), 'licensed reporting'),
    @('unapproved exclusion', ("xcrg -ccExclusionFile fixture.excl`n" + $native), 'Unapproved structural coverage exclusion')
)) {
    try {
        Assert-UnifiedNativeReportLog $case[1]
    } catch {
        if ($_.Exception.Message -notmatch $case[2]) { throw }
        Write-Output "PASS rejected $($case[0])"
        continue
    }
    throw "Fixture unexpectedly accepted $($case[0])"
}
