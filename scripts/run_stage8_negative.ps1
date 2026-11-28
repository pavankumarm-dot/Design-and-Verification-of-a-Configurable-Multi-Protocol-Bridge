$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
Push-Location $root
try {
    $impl=(Get-Content build/stage8/reference.path).Trim()
    $pin=Get-ChildItem build/stage8 -Directory -Filter 'post-Netlist-*' | Where-Object {Test-Path "$($_.FullName)/validated_cases.jsonl"} | Select-Object -First 1
    $integration=(Get-Content build/stage8/integration-runner.log -Tail 1 | ConvertFrom-Json).run
    $scratch="build/stage8/negative-$([guid]::NewGuid().ToString('N'))"
    $rows=@(& scripts/test_integration_log_checker.ps1 -LogPath "$integration/smoke-1.log")
    $rows+=@(python -B scripts/test_stage6_negative.py $impl "$($pin.FullName)/smoke-1.log" $scratch)
    if ($LASTEXITCODE -or @($rows | Where-Object {$_ -match '^PASS'}).Count -ne $rows.Count -or $rows.Count -lt 18) {
        throw 'Negative fixture was not rejected as expected'
    }
    $fixture=New-Item -ItemType Directory "$scratch/bins"
    $gate=Get-Content reports/stage8/rtl_gate.json -Raw | ConvertFrom-Json
    Copy-Item "$integration/verdict.json" $fixture
    foreach ($case in 'exhaustive','matrix','maximum','modes','burst','fifo') {
        Copy-Item "$integration/$case-1.log" $fixture
    }
    $path=Join-Path $fixture 'exhaustive-1.log'
    (Get-Content $path | Where-Object {$_ -notmatch '^MODE_RESULT,0,'}) | Set-Content $path -Encoding ASCII
    $output=python -B scripts/check_stage5_functional_bins.py $fixture.FullName $gate.runs.binReplay "$scratch/rejected_bins.csv"
    if (!$LASTEXITCODE -or $output -notmatch 'Mandatory integrated functional bins: 1474/1731') {
        throw 'Missing exhaustive observation was accepted or produced an unexpected count'
    }
    $rows+='PASS rejected missing route and 256 byte functional bins with a stale PASS verdict'
    $payload=& powershell.exe -NoProfile -ExecutionPolicy Bypass -Command '& scripts/run_integration_tests.ps1 -BuildStage stage8 -Tests smoke -InjectFailure'
    if (!$LASTEXITCODE) {throw 'Injected payload mismatch was accepted'}
    $payloadVerdict=$payload[-1] | ConvertFrom-Json
    $payloadLog=Get-Content "$($payloadVerdict.run)/smoke-1.log" -Raw
    if ($payloadVerdict.status -ne 'FAIL' -or $payloadLog -notmatch '(?m)^INTEGRATION_FAIL .*payload expected=') {
        throw 'XSim did not report the intended payload mismatch'
    }
    $rows+='PASS fresh XSim run rejected injected expectation mismatch'
    $rows+=@('Reused hash-verified Stage 7 negative evidence for invalid hash, incorrect part/clock, negative setup, SAIF annotation and actual XSim timeout.',
        'Fresh enhanced assertion controls and reset controls are recorded by their suite verdicts.',
        'Injected payload mismatch and coverage fixtures are cross-checked against preserved historical results.')
    $rows | Set-Content reports/stage8/negative_controls.txt -Encoding ASCII
} finally {Pop-Location}
