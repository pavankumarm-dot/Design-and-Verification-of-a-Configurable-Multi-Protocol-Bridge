param([ValidateRange(1,1800)][int]$TimeoutSeconds=240)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/invoke_vivado_tool.ps1"
$root=Split-Path $PSScriptRoot -Parent
$gate=Get-Content "$root/reports/stage5/pre_synthesis_gate.json" -Raw | ConvertFrom-Json
if($gate.status -ne 'PASS'){throw 'Stage 5A acceptance gate is not satisfied'}
$VivadoBin='P:\AMDDesignTools\2026.1\Vivado\bin'
$version=(& "$VivadoBin/vivado.bat" -version | Out-String)
if($version -notmatch 'vivado v2026\.1' -or $version -notmatch 'SW Build 6511674'){throw 'Unexpected Vivado build'}
$run=New-Item -ItemType Directory "$root/build/stage5/synthesis-$([guid]::NewGuid().ToString('N'))" -Force
Write-Output $run.FullName
$env:XILINX_LOCAL_USER_DATA='NO'
$env:TEMP=$run.FullName
$env:TMP=$run.FullName
$version | Set-Content "$run/tool-version.log"
foreach($phase in 'elaborate','synth','reports'){
    $start=Get-Date
    $log=Invoke-Tool $run.FullName $phase vivado "-mode batch -source ""$PSScriptRoot/stage5_synthesis.tcl"" -tclargs $phase"
    $marker=@{elaborate='STAGE5_RTL_ELABORATION_PASS';synth='STAGE5_SYNTH_PASS';reports='STAGE5_CHECKPOINT_AND_NETLIST_PASS'}[$phase]
    if($log -notmatch "(?m)^${marker}\r?$"){throw "Missing completion marker for $phase"}
    "$phase,$($start.ToString('o')),$((Get-Date).ToString('o')),$([math]::Round(((Get-Date)-$start).TotalSeconds,3))" | Add-Content "$run/runtime.csv"
    if($phase -eq 'synth' -and (Get-Item "$run/bridge_top_synth.dcp").Length -eq 0){throw 'Empty checkpoint'}
}
if((Get-Item "$run/bridge_top_funcsim.v").Length -eq 0){throw 'Empty netlist'}
