$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'check_assertion_log.ps1')
$good=@(
    'DEADLINE_REPORT enabled=100 created=2 completed=1 cancelled=1 expired=0 outstanding=0 failures=0'
    '$finish called at time : 1000 ns'
    'EXIT_CODE=0'
) -join [Environment]::NewLine
$negative=@(
    'ASSERT_FAIL D_LATE cycle=43 route=1'
    'DEADLINE_REPORT enabled=100 created=1 completed=0 cancelled=0 expired=1 outstanding=0 failures=1'
    '$finish called at time : 1000 ns'
    'EXIT_CODE=0'
) -join [Environment]::NewLine
function Reject([string]$Label,[scriptblock]$Action){
    try{$null=& $Action}catch{"PASS rejected $Label";return}
    throw "Accepted bad fixture: $Label"
}
$null=Read-AssertionLog $good
'PASS valid completion accounting'
$null=Read-AssertionLog $negative D_LATE
'PASS specific expected negative control'
Reject 'unexpected failure' {Read-AssertionLog $negative}
Reject 'missing expected failure' {Read-AssertionLog $good D_LATE}
Reject 'wrong property' {Read-AssertionLog $negative D_MISSING}
Reject 'missing terminal marker' {Read-AssertionLog ($good -replace '(?m)^\$finish.*','')}
Reject 'unresolved obligation' {Read-AssertionLog ($good.Replace('outstanding=0','outstanding=1'))}
Reject 'inconsistent counters' {Read-AssertionLog ($good.Replace('created=2','created=3'))}
Reject 'timeout' {Read-AssertionLog ($good.Replace('EXIT_CODE=0','EXIT_CODE=TIMEOUT'))}
Reject 'partial activation records' {Read-AssertionLog $good -Rules}

$fixtures=Join-Path (Split-Path $PSScriptRoot -Parent) "build/stage4/parser-$([guid]::NewGuid().ToString('N'))"
New-Item -ItemType Directory -Force $fixtures | Out-Null
Reject 'missing coverage database' {Assert-Stage4CoverageArtifact "$fixtures/missing" Database}
New-Item -ItemType File "$fixtures/empty.CCInfo" | Out-Null
Reject 'empty coverage database' {Assert-Stage4CoverageArtifact "$fixtures/empty.CCInfo" Database}
Reject 'missing native report' {Assert-Stage4CoverageArtifact "$fixtures/absent" Report}
New-Item -ItemType Directory "$fixtures/invalid" | Out-Null
'Simulator words without any count' | Set-Content "$fixtures/invalid/report.txt"
Reject 'malformed native report' {Assert-Stage4CoverageArtifact "$fixtures/invalid" Report}
