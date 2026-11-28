param([string]$Implementation='build/stage6/implementation',[switch]$Corrected)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/invoke_vivado_tool.ps1"
$root=Split-Path $PSScriptRoot -Parent
$source=(Resolve-Path -LiteralPath $Implementation).Path
$VivadoBin='P:/AMDDesignTools/2026.1/Vivado/bin'
$TimeoutSeconds=120
$label=if($Corrected){'corrected'}else{'baseline'}
$dir=(New-Item -ItemType Directory "$root/build/stage6br/$label-smoke-$([guid]::NewGuid().ToString('N'))").FullName
Write-Output $dir
$env:TEMP=$dir
$env:TMP=$dir
$env:XILINX_LOCAL_USER_DATA='NO'
$glbl='P:/AMDDesignTools/2026.1/Vivado/data/verilog/src/glbl.v'
$bench="$root/verification/vivado/post_implementation/tb_stage6_timing.sv"
$null=Invoke-Tool $dir netlist xvlog """$source/bridge_top_timesim.v"" ""$glbl"""
$null=Invoke-Tool $dir bench xvlog "--sv ""$bench"""
$annotation=Invoke-Tool $dir annotate xelab "work.tb_stage6_timing work.glbl -L simprims_ver -L unisims_ver -L secureip -debug typical -s routed_timing -sdfmax ""/tb_stage6_timing/dut=$source/bridge_top_timesim.sdf"""
if ($annotation -notmatch 'SDF backannotation was successful') { throw 'Failed backannotation' }
'log_wave -r /tb_stage6_timing/*','run all','quit' | Set-Content "$dir/wave.tcl" -Encoding ASCII
foreach ($offset in 0,5) {
    $log=Invoke-Tool $dir "smoke-$offset" xsim "routed_timing -onerror quit -tclbatch wave.tcl -wdb smoke-$offset.wdb -testplusarg ""RESET_OFFSET=$offset"""
    if ($log -notmatch '(?m)^STAGE6_TIMING_SMOKE_PASS\r?$' -or $log -notmatch '(?m)^\$finish called') { throw 'Incomplete historical timing smoke' }
    $hits=@($log -split '\r?\n' | Where-Object {$_ -match 'Timing violation in scope'})
    if ($Corrected) {
        if ($hits | Where-Object {$_ -notmatch '/dut/u_reset/'}) { throw 'Corrected smoke has downstream timing violation' }
    } elseif ($offset -eq 0) {
        foreach ($reg in 'sda_p','scl_m','scl_s') {
            if (@($hits | Where-Object {$_ -match "/dut/u_is/${reg}_reg/" -and $_ -match '\$removal violation'}).Count -ne 1) {
                throw "Expected historical removal violation at $reg"
            }
        }
        if ($hits.Count -ne 3) { throw 'Additional unexpected historical timing diagnostic' }
    } elseif ($hits.Count) { throw 'Unexpected timing violation at 305 ns' }
    $hits
}
