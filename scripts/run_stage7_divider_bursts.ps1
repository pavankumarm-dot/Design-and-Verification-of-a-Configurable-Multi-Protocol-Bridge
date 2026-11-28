$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/invoke_vivado_tool.ps1"
$VivadoBin='P:/AMDDesignTools/2026.1/Vivado/bin'
$TimeoutSeconds=300
$base="$root/verification/vivado"
$run=(New-Item -ItemType Directory "$root/build/stage7/divider-bursts-$([guid]::NewGuid().ToString('N'))").FullName
$env:TEMP=$run
$env:TMP=$run
$env:XILINX_LOCAL_USER_DATA='NO'
$source=Get-Content "$base/integration/common/bridge_scenarios.svh" -Raw
$declaration='    task automatic run_integrated_scenario;'
$source.Replace($declaration,('    '+[char]96+'include "stage7_divider_bursts.svh"'+[Environment]::NewLine+$declaration)).Replace('            "performance":performance();','            "divider_bursts":stage7_divider_bursts();') |
    Set-Content "$run/bridge_scenarios.svh" -Encoding ASCII
$models=Get-Content "$base/integration/common/bridge_models.svh" -Raw
$models.Replace('if(scenario=="random" || scenario=="maximum" || scenario=="performance" || $test$plusargs("WAVES"))',
    'if(scenario=="divider_bursts")') | Set-Content "$run/bridge_models.svh" -Encoding ASCII
Copy-Item "$base/integration/tb_bridge_integrated.sv" $run
$manifest=Invoke-Tool $run manifest vivado "-mode batch -source ""$PSScriptRoot/export_rtl_sources.tcl"""
$files=@([regex]::Matches($manifest,'(?m)^RTL_SOURCE=([^\r\n]+)') | ForEach-Object {$_.Groups[1].Value})
if ($files.Count -ne 12) {throw 'Incomplete RTL manifest'}
$sources=($files | ForEach-Object {'"{0}"' -f $_}) -join ' '
$null=Invoke-Tool $run compile xvlog "--sv -i ""$run"" -i ""$base/integration/common"" -i ""$base/performance"" $sources tb_bridge_integrated.sv"
$null=Invoke-Tool $run elaborate xelab 'work.tb_bridge_integrated -s divider_bursts'
$log=Invoke-Tool $run bursts xsim 'divider_bursts -onerror quit -runall -testplusarg "CASE=divider_bursts" -testplusarg "SEED=1"'
if ($log -notmatch 'INTEGRATION_RESULT divider_bursts seed=1 checks=\d+ failures=0 delivered=156') {throw "Divider burst suite failed in $run"}
$run
