$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/invoke_vivado_tool.ps1"
$VivadoBin='P:/AMDDesignTools/2026.1/Vivado/bin'
$TimeoutSeconds=180
$base="$root/verification/vivado"
$run=(New-Item -ItemType Directory -Force "$root/build/stage8/demo-$([guid]::NewGuid().ToString('N'))").FullName
$env:TEMP=$run
$env:TMP=$run
$env:XILINX_LOCAL_USER_DATA='NO'
$src=Get-Content "$base/integration/common/bridge_scenarios.svh" -Raw
$d='    task automatic run_integrated_scenario;'
$src.Replace($d,('    '+[char]96+'include "bridge_demo.svh"'+[Environment]::NewLine+$d)).Replace('            "performance":performance();','            "demo":stage8_demo();') |
    Set-Content "$run/bridge_scenarios.svh" -Encoding ASCII
Copy-Item "$base/integration/tb_bridge_integrated.sv" $run
$manifest=Invoke-Tool $run manifest vivado "-mode batch -source ""$PSScriptRoot/export_rtl_sources.tcl"""
$files=@([regex]::Matches($manifest,'(?m)^RTL_SOURCE=([^\r\n]+)') | ForEach-Object {$_.Groups[1].Value})
if ($files.Count -ne 12) {throw 'Incomplete RTL manifest'}
$argsText=($files | ForEach-Object {'"{0}"' -f $_}) -join ' '
$null=Invoke-Tool $run bench xvlog "--sv -d STAGE5_PIN_ONLY -i ""$run"" -i ""$base/integration/common"" -i ""$base/post_synthesis"" -i ""$base/demo"" $argsText tb_bridge_integrated.sv"
$null=Invoke-Tool $run elaborate xelab 'work.tb_bridge_integrated -debug typical -s stage8_demo'
Copy-Item "$base/demo/waves.tcl" $run
$log=Invoke-Tool $run demo xsim 'stage8_demo -onerror quit -tclbatch waves.tcl -testplusarg "CASE=demo" -testplusarg "WAVES" -wdb demo.wdb'
if ($log -notmatch '(?m)^DEMO_COMPLETE,28\r?$' -or $log -notmatch 'INTEGRATION_RESULT demo seed=1 checks=\d+ failures=0 delivered=28') {throw "Demo failed in $run"}
New-Item -ItemType Directory -Force "$root/reports/stage8" | Out-Null
python -B "$PSScriptRoot/record_stage8_demo.py" $run "$root/reports/stage8"
if ($LASTEXITCODE) {throw 'Demo evidence invalid'}
$run | Set-Content "$root/build/stage8/demo.path" -Encoding ASCII
$run
