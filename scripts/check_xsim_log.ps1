function Read-XsimVerdict {
    param([string]$Text, [uint32]$Seed, [switch]$NegativeControl)
    $lines = $Text -split '\r?\n' | ForEach-Object { $_.Trim() }
    function Require-Line([string]$Pattern) {
        $found = @($lines | Where-Object { $_ -cmatch $Pattern })
        if ($found.Count -ne 1) { throw "Expected one matching line for $Pattern, got $($found.Count)" }
        [regex]::Match($found[0], $Pattern)
    }

    $bad = @($lines | Where-Object {
        $_ -match '^(?:ERROR:|FATAL:|Expected a switch|Usage:|FAIL:|TEST FAILED|GEN ERROR|DRV ERROR|\[DIR FAIL|\[SCB\](?: ERROR|.* : FAIL\b)|DIR FAIL:)'
    })
    if ($bad.Count) { throw "Failure diagnostic: $($bad[0])" }

    $seedLine = Require-Line '^Random seed = (\d+)$'
    if ($seedLine.Groups[1].Value -ne "$Seed") { throw "Incorrect seed: $($seedLine.Value)" }
    $summary = Require-Line '^generated=(\d+) driven=(\d+) expected=(\d+) observed=(\d+) checked=(\d+)$'
    $directed = Require-Line '^\[DIR\] (\d+) extra expected transactions, (\d+) directed checks$'
    $generatedTotal, $driven, $expected, $observed, $checked = $summary.Groups[1..5] | ForEach-Object { [int]$_.Value }
    $extra = [int]$directed.Groups[1].Value
    $generated = $generatedTotal - $extra
    if ($generated -ne 108 -or $driven -ne 108 -or $extra -ne 25 -or $expected -ne 133 -or
        $observed -ne 133 -or $checked -ne 133 -or $directed.Groups[2].Value -ne '58') {
        throw "Unexpected transaction or directed counts: $($summary.Value); $($directed.Value)"
    }
    $errors = Require-Line '^missing=(\d+) unexpected/duplicate=(\d+) scoreboard_errors=(\d+) driver_errors=(\d+)$'
    if ($errors.Groups[1..4].Value -ne '0') { throw "Transaction errors: $($errors.Value)" }
    $null = Require-Line '^transaction problems = 0$'

    $comparisons = @($lines | Where-Object { $_ -cmatch '^\[SCB\]' })
    if ($comparisons.Count -ne 133) { throw "Expected 133 scoreboard entries, got $($comparisons.Count)" }
    $modes = @{}
    for ($index = 0; $index -lt $comparisons.Count; $index++) {
        $record = [regex]::Match($comparisons[$index], '^\[SCB\] #(\d+) mode=([0-5]) .+ : PASS(?:\s+\(expected-error case\))?$')
        if (!$record.Success -or [int]$record.Groups[1].Value -ne ($index + 1)) {
            throw "Invalid scoreboard comparison: $($comparisons[$index])"
        }
        $modes[$record.Groups[2].Value] = $true
    }
    if ($modes.Count -ne 6) { throw 'Expected all six conversion modes' }

    $coverage = [ordered]@{}
    $bins = [ordered]@{cg_mode_data=55; cg_spi=24; cg_i2c=14; cg_baud=3; cg_sdiv=3; cg_error=9}
    foreach ($name in $bins.Keys) {
        $entry = Require-Line "^$name\s*:\s*(\d+\.\d+) %\s+\($($bins[$name]) bins(?:[: ,].*)?\)$"
        if ($entry.Groups[1].Value -ne '100.00') { throw "Incomplete coverage: $($entry.Value)" }
        $coverage[$name] = $bins[$name]
    }
    $null = Require-Line '^traffic tier \(99 bins\)\s*:\s*100\.00 %\s+goal >= 80\s*:\s*MET$'
    $null = Require-Line '^all groups\s+\(108 bins\)\s*:\s*100\.00 %$'

    $engine = Require-Line '^engine self-test: PASS \(\s*(A4 evaluated on most clocks|negative control fired)\)$'
    $account = Require-Line '^clocks \(plain code\)=(\d+)\s+canary cover=(\d+)\s+negative-control failures=(\d+) \(sink_start events=(\d+)\)$'
    $clocks, $canary, $deliberate, $starts = $account.Groups[1..4] | ForEach-Object { [int]$_.Value }
    $simAssertions = @($lines | Where-Object { $_ -cmatch '^Time: .* Started: .* Scope:' })
    $expectedDeliberate = if ($NegativeControl) { $starts } else { 0 }
    $expectedEngine = if ($NegativeControl) { 'negative control fired' } else { 'A4 evaluated on most clocks' }
    if ($starts -le 0 -or $deliberate -ne $expectedDeliberate -or
        $simAssertions.Count -ne $expectedDeliberate -or $engine.Groups[1].Value -ne $expectedEngine) {
        throw "Unexpected assertion execution: $($account.Value)"
    }
    if (@($simAssertions | Where-Object { $_ -notmatch 'Scope: /tb_top/sva_i File: .+[/\\]assertions\.sv Line:78$' }).Count) {
        throw 'Unexpected simulator assertion diagnostic'
    }
    $assertions = [ordered]@{}
    for ($i = 1; $i -le 12; $i++) {
        $property = Require-Line "^A$i\s+.+ passes=(\d+)\s+antecedent_hits=(\d+)\s+failures=(\d+)$"
        $passes, $hits, $fails = $property.Groups[1..3] | ForEach-Object { [int]$_.Value }
        if ($passes -le 0 -or $hits -le 0 -or $fails -ne 0 -or ($i -eq 4 -and $passes -le $clocks / 2)) {
            throw "Invalid production assertion result: $($property.Value)"
        }
        $assertions["A$i"] = [ordered]@{passes=$passes; hits=$hits; failures=$fails}
    }
    $null = Require-Line '^total assertion failures = 0$'
    $null = Require-Line '^vacuous assertions = 0 \(each counts against the verdict\)$'
    $verdict = Require-Line '^TEST PASSED: 133 transactions, 0 scoreboard problems, 0 assertion failures$'
    $finish = Require-Line '^\$finish called at time : \d+ \w+ : File ".+[/\\]testbench\.sv" Line 109$'
    if ([array]::IndexOf($lines, $verdict.Value) -ge [array]::IndexOf($lines, $finish.Value)) {
        throw 'The final PASS verdict must precede testbench completion'
    }

    [ordered]@{
        status='PASS'; seed=$Seed; negative_control=[bool]$NegativeControl
        generated=$generated; driven=$driven; additional=$extra
        expected=$expected; observed=$observed; successful=$checked
        missing=0; duplicates=0; scoreboard_errors=0; driver_errors=0
        directed_checks=58; functional_bins=$coverage; functional_bins_total=108
        assertions=$assertions; canary_hits=$canary; sink_starts=$starts
        deliberate_failures=$deliberate; comparisons=@($comparisons | ForEach-Object { $_ -replace '\s+', ' ' })
    }
}
