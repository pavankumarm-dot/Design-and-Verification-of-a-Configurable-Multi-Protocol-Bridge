param([Parameter(Mandatory)][string]$Implementation,[int]$TimeoutSeconds=120,[ValidateRange(0,9)][int]$ResetOffset=0)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/invoke_vivado_tool.ps1"
$root=Split-Path $PSScriptRoot -Parent
$VivadoBin='P:/AMDDesignTools/2026.1/Vivado/bin'
$source=(Resolve-Path -LiteralPath $Implementation).Path
$dir=(New-Item -ItemType Directory "$root/build/stage6/sdf-$([guid]::NewGuid().ToString('N'))").FullName
Write-Output $dir
$env:TEMP=$dir
$env:TMP=$dir
$env:XILINX_LOCAL_USER_DATA='NO'
$glbl='P:/AMDDesignTools/2026.1/Vivado/data/verilog/src/glbl.v'
$bench="$root/verification/vivado/post_implementation/tb_stage6_timing.sv"
$null=Invoke-Tool $dir netlist xvlog """$source/bridge_top_timesim.v"" ""$glbl"""
$null=Invoke-Tool $dir bench xvlog "--sv ""$bench"""
$elab=Invoke-Tool $dir annotate xelab "work.tb_stage6_timing work.glbl -L simprims_ver -L unisims_ver -L secureip -s routed_timing -sdfmax ""/tb_stage6_timing/dut=$source/bridge_top_timesim.sdf"""
if($elab -notmatch 'SDF backannotation was successful'){throw 'No successful SDF backannotation'}
$log=Invoke-Tool $dir smoke xsim "routed_timing -onerror quit -runall -testplusarg ""RESET_OFFSET=$ResetOffset"""
if($log -notmatch '(?m)^STAGE6_TIMING_SMOKE_PASS\r?$' -or $log -notmatch '(?m)^\$finish called' -or $log -match '(?i)timing violation'){throw 'Timing capability smoke unsuccessful'}
