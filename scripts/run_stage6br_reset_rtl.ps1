param([ValidateSet('stage6br','stage8')][string]$BuildStage='stage6br', [int]$TimeoutSeconds=180)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/invoke_vivado_tool.ps1"
$root=Split-Path $PSScriptRoot -Parent
$VivadoBin='P:/AMDDesignTools/2026.1/Vivado/bin'
$dir=(New-Item -ItemType Directory "$root/build/$BuildStage/reset-rtl-$([guid]::NewGuid().ToString('N'))").FullName
Write-Output $dir
$env:TEMP=$dir
$env:TMP=$dir
$env:XILINX_LOCAL_USER_DATA='NO'
$tb="$root/verification/vivado"
$manifest=Invoke-Tool $dir manifest vivado "-mode batch -source ""$PSScriptRoot/export_rtl_sources.tcl"""
$files=@([regex]::Matches($manifest,'(?m)^RTL_SOURCE=([^\r\n]+)') | ForEach-Object {$_.Groups[1].Value})
if($files.Count -ne 12) {throw 'Invalid production manifest'}
$rtl=($files | ForEach-Object {"""$_"""}) -join ' '
$null=Invoke-Tool $dir compile-unit xvlog "--sv ""$root/rtl/reset_synchronizer.sv"" ""$tb/reset/tb_reset_synchronizer.sv"""
$null=Invoke-Tool $dir elaborate-unit xelab 'work.tb_reset_synchronizer -s reset_unit'
$unit = foreach ($trial in 'positive','missing','premature','transition') {
    $logPath = "$dir/unit-$trial.log"
    try { $log = Invoke-Tool $dir "unit-$trial" xsim "reset_unit -runall -onerror quit -testplusarg ""TRIAL=$trial""" }
    catch {
        if ($trial -eq 'positive') { throw }
        $log = Get-Content -LiteralPath $logPath -Raw
    }
    $result = [regex]::Match($log, '(?m)^RESET_UNIT_PASS checks=(\d+) assertions=(\d+) releases=(\d+)\r?$')
    if ($trial -eq 'positive') {
        if (!$result.Success -or $log -notmatch '(?m)^\$finish called') { throw 'Missing reset unit completion' }
    } else {
        $expected = @{missing='RESET_MISSING';premature='RESET_TRANSITION release';transition='RESET_TRANSITION unexpected'}
        if ($result.Success -or $log -notmatch "(?m)^Fatal: $($expected[$trial])") { throw "Invalid negative control $trial" }
    }
    [pscustomobject]@{Trial=$trial;Verdict='PASS';Checks=$result.Groups[1].Value;Assertions=$result.Groups[2].Value;Releases=$result.Groups[3].Value;Log=$logPath.Substring($root.Length+1)}
}
$unit | Export-Csv "$root/reports/$BuildStage/reset_unit_results.csv" -NoTypeInformation
$checkers = 'bridge_completion_checker','bridge_invariant_checker','bridge_assertions_vivado' | ForEach-Object {"""$tb/assertions/$_.sv"""}
$null=Invoke-Tool $dir compile-integration xvlog "--sv -d STAGE6BR_RESET_CASES -i ""$tb/integration/common"" -i ""$tb/reset"" $rtl ""$tb/integration/tb_bridge_integrated.sv"" $checkers"
$null=Invoke-Tool $dir elaborate-integration xelab 'work.tb_bridge_integrated -s reset_integration'
$log=Invoke-Tool $dir integrated xsim 'reset_integration -runall -onerror quit -testplusarg "CASE=resetextended"'
. "$PSScriptRoot/check_integration_log.ps1"
. "$PSScriptRoot/check_assertion_log.ps1"
$verdict=Read-IntegrationVerdict $log resetextended 1
$assertions=Read-AssertionLog $log -Rules
$cases=@([regex]::Matches($log,'(?m)^RESET_CASE,([^,]+),(\d+),(\d+),0\r?$'))
if ($cases.Count -ne 20 -or @($cases | ForEach-Object {$_.Groups[1].Value} | Sort-Object -Unique).Count -ne 20 -or $verdict.account.delivered -ne 20) {
    throw "Reset integration cases or decoded deliveries missing. See $dir/integrated.log"
}
$cases | ForEach-Object {
    [pscustomobject]@{Case=$_.Groups[1].Value;RecoveryRoute=$_.Groups[2].Value;Checks=$_.Groups[3].Value;Verdict='PASS'}
} | Export-Csv "$root/reports/$BuildStage/reset_integration_results.csv" -NoTypeInformation
$assertions | ConvertTo-Json -Depth 10 | Set-Content "$dir/assertion-verdict.json"
$verdict | ConvertTo-Json -Depth 10 | Set-Content "$dir/integration-verdict.json"
