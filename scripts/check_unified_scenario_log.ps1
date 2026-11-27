function Read-UnifiedScenarioLog([string]$Log) {
    if ($Log -notmatch '(?m)^\$finish called at time' -or $Log -notmatch '(?m)^EXIT_CODE=0\r?$' -or
        $Log -match '(?m)^(?:ERROR:|FATAL:|EXIT_CODE=TIMEOUT|ASSERT_FAIL )') {
        throw 'Incomplete or failed unified simulation'
    }
    $expected = @('smoke','exhaustive','matrix','burst','fifo','modes','arbitration','errors','reset','maximum') |
        ForEach-Object { "$_,1" }
    $expected += @(1,7,42,123,2026 | ForEach-Object { "random,$_" })
    $expected += 'performance,1'
    $begins = @([regex]::Matches($log,'(?m)^UNIFIED_BEGIN,(\w+,\d+)\r?$') | ForEach-Object { $_.Groups[1].Value })
    $cases = @([regex]::Matches($log,'(?m)^INTEGRATION_RESULT (\w+) seed=(\d+) checks=([1-9]\d*) failures=0 delivered=(\d+)\r?$'))
    $done = @($cases | ForEach-Object { "$($_.Groups[1].Value),$($_.Groups[2].Value)" })
    if (($expected -join '|') -cne ($begins -join '|') -or ($expected -join '|') -cne ($done -join '|') -or
        [regex]::Matches($log,'(?m)^UNIFIED_PASS\r?$').Count -ne 1) { throw 'Missing or unexpected scenario verdict' }
    $cases
}

function Assert-UnifiedNativeReportLog([string]$Log) {
    if ($Log -notmatch 'Code Coverage Report Generation done' -or $Log -notmatch '(?m)^EXIT_CODE=0\r?$' -or
        $Log -match '(?im)^\s*(?:ERROR:|FATAL:)|license.*(?:reject|not available|required|fail)') {
        throw 'XCRG did not complete licensed reporting'
    }
    if ($Log -match '(?i)(?:--?ccExclusionFile|--?cc_excl)\b') {
        throw 'Unapproved structural coverage exclusion'
    }
}
