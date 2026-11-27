param(
    [Parameter(Mandatory)][string]$SynthesisRun,
    [Parameter(Mandatory)][string]$SuccessfulNetlistSmoke
)
$ErrorActionPreference='Stop'
$runner="$PSScriptRoot/run_stage5_post_simulation.ps1"
$build=New-Item -ItemType Directory "$PSScriptRoot/../build/stage5/negative-$([guid]::NewGuid().ToString('N'))" -Force
try {
    & $runner -SynthesisRun "$build/missing" -Design Netlist
    throw 'Unexpected acceptance of missing path'
} catch {
    if($_.Exception.Message -notmatch 'Cannot find path'){throw}
    'PASS missing netlist location rejected'
}
try {
    $null=& $runner -SynthesisRun $SynthesisRun -Design Netlist -InjectMismatch
    throw 'Unexpected acceptance of injected mismatch'
} catch {
    if($_.Exception.Message -notmatch 'Netlist smoke-1 failed validation'){throw}
    'PASS injected expected-payload mismatch rejected by actual netlist simulation'
}
$old=Get-Content -LiteralPath $SuccessfulNetlistSmoke -Raw
foreach($key in 'malformed-result','missing-completion'){
    $text=if($key -eq 'malformed-result'){
        $old -replace '(?m)^INTEGRATION_RESULT[^\r\n]*','INTEGRATION_RESULT malformed'
    } else {
        $old -replace '(?m)^\$finish called[^\r\n]*',''
    }
    $path="$build/$key.log"
    $text | Set-Content $path -Encoding ASCII
    cmd /d /c "python -B ""$PSScriptRoot/check_stage5_post_log.py"" ""$path"" smoke 1 > ""$build/$key-check.log"" 2>&1"
    if($LASTEXITCODE -eq 0 -or (Get-Content "$build/$key-check.log" -Raw) -notmatch 'Missing clean completion/result record'){
        throw "Wrong validator response to $key"
    }
    "PASS $key rejected"
}
