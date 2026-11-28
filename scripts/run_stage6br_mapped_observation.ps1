param([Parameter(Mandatory)][string]$Implementation,[int[]]$Phases=@(0,5000))
$ErrorActionPreference='Stop'
. "$PSScriptRoot/invoke_vivado_tool.ps1"
$root=Split-Path $PSScriptRoot -Parent
$impl=(Resolve-Path -LiteralPath $Implementation).Path
$VivadoBin='P:/AMDDesignTools/2026.1/Vivado/bin'
$TimeoutSeconds=120
$work=(New-Item -ItemType Directory "$root/build/stage6br/mapped-observation-$([guid]::NewGuid().ToString('N'))").FullName
$env:TEMP=$work
$env:TMP=$work
$env:XILINX_LOCAL_USER_DATA='NO'
Write-Output $work
$glbl='P:/AMDDesignTools/2026.1/Vivado/data/verilog/src/glbl.v'
$bench="$root/verification/vivado/reset/tb_stage6br_timing.sv"
$null=Invoke-Tool $work compile-netlist xvlog """$impl/bridge_top_timesim.v"" ""$glbl"""
$null=Invoke-Tool $work compile-bench xvlog "--sv -d STAGE6BR_OBSERVE_MAPPED ""$bench"""
foreach ($corner in 'max','min') {
    $annotation=Invoke-Tool $work "annotate-$corner" xelab "work.tb_stage6br_timing work.glbl -L simprims_ver -L unisims_ver -L secureip -s mapped_$corner -sdf$corner ""/tb_stage6br_timing/dut=$impl/bridge_top_timesim.sdf"""
    if ($annotation -notmatch 'SDF backannotation was successful') {throw "Missing $corner annotation"}
    foreach ($phase in $Phases) {
        $log=Invoke-Tool $work "$corner-$phase" xsim "mapped_$corner -onerror quit -runall -testplusarg ""PHASE_PS=$phase"""
        if ($log -notmatch '(?m)^STAGE6BR_TIMING_SMOKE_PASS\r?$' -or $log -notmatch '(?m)^\$finish called') {throw 'Incomplete mapped reset observation'}
        $log -split '\r?\n' | Where-Object {$_ -match '^RESET_RELEASE_PS|^MAPPED_RESET|^PUBLIC_UNKNOWN_EVENTS|Timing violation'}
    }
}
