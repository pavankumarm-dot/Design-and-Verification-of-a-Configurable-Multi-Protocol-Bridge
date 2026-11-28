param([int[]]$Workload=(0..9))
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/invoke_vivado_tool.ps1"
$VivadoBin='P:/AMDDesignTools/2026.1/Vivado/bin'
$TimeoutSeconds=300
$base="$root/verification/vivado"
$row=Import-Csv "$root/reports/stage6br/artifact_manifest.csv" | Where-Object RelativePath -Match '/bridge_top_routed\.dcp$'
$checkpoint=Join-Path $root $row.RelativePath
if ((Get-FileHash $checkpoint).Hash -ne $row.SHA256) {throw 'Checkpoint hash mismatch'}
$run=(New-Item -ItemType Directory "$root/build/stage7/activity-$([guid]::NewGuid().ToString('N'))").FullName
$env:TEMP=$run
$env:TMP=$run
$env:XILINX_LOCAL_USER_DATA='NO'
$source=Get-Content "$base/integration/common/bridge_scenarios.svh" -Raw
$declaration='    task automatic run_integrated_scenario;'
$source=$source.Replace($declaration,('    '+[char]96+'include "stage7_activity.svh"'+[Environment]::NewLine+$declaration))
$source=$source.Replace('            "performance":performance();','            "activity":stage7_activity();')
$source | Set-Content "$run/bridge_scenarios.svh" -Encoding ASCII
Copy-Item "$base/integration/tb_bridge_integrated.sv" $run
$impl=Split-Path $checkpoint
$null=Invoke-Tool $run design xvlog """$impl/bridge_top_funcsim.v"" ""$VivadoBin/../data/verilog/src/glbl.v"""
$null=Invoke-Tool $run bench xvlog "--sv -d STAGE5_PIN_ONLY -i ""$run"" -i ""$base/integration/common"" -i ""$base/post_synthesis"" -i ""$base/performance"" tb_bridge_integrated.sv"
$elab=Invoke-Tool $run elaborate xelab 'work.tb_bridge_integrated work.glbl -L unisims_ver -L unimacro_ver -L secureip -debug typical -s stage7_activity'
if ($elab -notmatch 'Built simulation snapshot stage7_activity') {throw 'Missing activity snapshot'}
if ($Workload -contains 0) {
    Copy-Item "$base/performance/stage7_xsim_capabilities.tcl" "$run/capabilities.tcl"
    $commands=Invoke-Tool $run xsim-capabilities xsim 'stage7_activity -onerror quit -tclbatch capabilities.tcl'
    if ($commands -notmatch '(?m)^SAIF=.*open_saif' -or $commands -notmatch '(?m)^VCD=.*open_vcd') {
        throw 'Missing XSim logging capability evidence'
    }
}
Copy-Item "$base/performance/stage7_activity.tcl" "$run/activity.tcl"
foreach ($id in $Workload) {
    $log=Invoke-Tool $run "workload-$id" xsim "stage7_activity -onerror quit -tclbatch activity.tcl -testplusarg ""CASE=activity"" -testplusarg ""WORKLOAD=$id"" -testplusarg ""SEED=1"" -wdb workload-$id.wdb"
    if ($log -notmatch "(?m)^ACTIVITY_END,$id,\d+,\d+,\d+" -or $log -notmatch 'INTEGRATION_RESULT activity seed=1 checks=\d+ failures=0 delivered=\d+' -or
        !(Test-Path "$run/activity.saif") -or !(Get-Item "$run/activity.saif").Length) {throw "Invalid activity evidence for workload $id in $run"}
    $point=(New-Item -ItemType Directory "$run/workload-$id").FullName
    Move-Item "$run/activity.saif" "$point/activity.saif"
    $power=Invoke-Tool $point power vivado "-mode batch -source ""$PSScriptRoot/stage7_activity_power.tcl"" -tclargs ""$checkpoint"" activity.saif"
    if ($power -notmatch '(?m)^STAGE7_ACTIVITY_POWER_COMPLETE\r?$') {throw "Missing power completion for workload $id"}
}
$run
