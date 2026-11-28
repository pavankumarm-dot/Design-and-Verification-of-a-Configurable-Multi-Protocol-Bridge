param([int]$TimeoutSeconds=300)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
Push-Location $root
try {
    $work=(New-Item -ItemType Directory -Force "$root/build/stage8").FullName
    $null=New-Item -ItemType Directory -Force "$root/reports/stage8"
    $env:TEMP=$work
    $env:TMP=$work
    $env:XILINX_LOCAL_USER_DATA='NO'
    $commands=[ordered]@{
        unit='& scripts/run_unit_tests.ps1 -BuildStage stage8'
        integration='& scripts/run_integration_tests.ps1 -BuildStage stage8 -Tests all'
        legacy='& scripts/run_full_verification.ps1 -BuildStage stage8 -Checker Original -Suite legacy'
        enhanced='& scripts/run_full_verification.ps1 -BuildStage stage8 -Suite unit,integrated,legacy,controls,rulecontrols,closure,fixed,flush_handoff'
        'functional-replay'='& scripts/run_integration_tests.ps1 -BuildStage stage8 -Tests fifo,arbitration,errors,reset'
        'reset-rtl'='& scripts/run_stage6br_reset_rtl.ps1 -BuildStage stage8'
    }
    foreach ($suite in $commands.Keys) {
        $log=Join-Path $work "$suite-runner.log"
        if (Test-Path -LiteralPath $log) {
            Move-Item -LiteralPath $log -Destination "$log.$([guid]::NewGuid().ToString('N')).prior"
        }
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$($commands[$suite]) -TimeoutSeconds $TimeoutSeconds" > $log
        if ($LASTEXITCODE) { throw "Regression failed: $log" }
        Write-Output "$suite complete"
    }
    & python -B scripts/check_stage6br_regression.py stage8
    if ($LASTEXITCODE) { throw 'RTL acceptance checks failed' }
} finally {
    Pop-Location
}
