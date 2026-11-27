param([string]$LogPath = (Join-Path (Split-Path $PSScriptRoot -Parent) 'reports/stage3/integrated/smoke-1.log'))
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'check_integration_log.ps1')
$good=Get-Content -LiteralPath $LogPath -Raw
$null=Read-IntegrationVerdict $good smoke 1
'PASS real smoke baseline'
function Reject-Log([string]$Label,[string]$Log){
    try{$null=Read-IntegrationVerdict $Log smoke 1}
    catch{"PASS rejected $Label";return}
    throw "Unexpected acceptance: $Label"
}
Reject-Log 'missing pass marker' ($good -replace '(?m)^INTEGRATION_RESULT .*','')
Reject-Log 'missing expected output' ($good -replace '(?m)^ACCOUNT,[^\r\n]+','ACCOUNT,12,12,12,0,0,11,11,0,0,0,0,1,0,0,0')
Reject-Log 'unexpected duplicate output' ($good -replace '(?m)^ACCOUNT,[^\r\n]+','ACCOUNT,12,12,12,0,0,13,12,0,0,0,1,0,0,0,0')
Reject-Log 'timeout' ($good -replace 'EXIT_CODE=0','EXIT_CODE=TIMEOUT')
Reject-Log 'incomplete simulation' ($good -replace '(?m)^\$finish .*','')
Reject-Log 'missing process status' ($good -replace '(?m)^EXIT_CODE=0','')
Reject-Log 'inconsistent mode counts' ($good -replace 'MODE_RESULT,0,2,','MODE_RESULT,0,3,')
Reject-Log 'inconsistent delivery summary' ($good -replace 'delivered=12','delivered=11')
Reject-Log 'deliberate mismatch marker' ($good + [Environment]::NewLine + 'INTEGRATION_FAIL payload differs')
