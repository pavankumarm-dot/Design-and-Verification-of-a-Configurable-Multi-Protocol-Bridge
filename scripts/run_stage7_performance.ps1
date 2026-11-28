$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
Push-Location $root
try {
    $env:XILINX_LOCAL_USER_DATA='NO'
    $env:TEMP=(Resolve-Path 'build/stage7').Path
    $env:TMP=$env:TEMP
    $output=& "$PSScriptRoot/run_integration_tests.ps1" -BuildStage stage7 -Tests performance,maximum,fifo
    $verdict=$output[-1] | ConvertFrom-Json
    if (!$verdict -or $verdict.status -ne 'PASS') {throw 'Reference protocol performance gate failed'}
    $data=& "$PSScriptRoot/read_integration_performance.ps1" $verdict.run
    $data.Transactions | Export-Csv -NoTypeInformation reports/stage7/performance_transactions.csv
    $data.Summary | Export-Csv -NoTypeInformation reports/stage7/throughput_results.csv
    $verdict.run
} finally {Pop-Location}
