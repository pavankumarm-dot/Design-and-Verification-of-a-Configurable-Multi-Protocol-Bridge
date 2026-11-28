$Frequency=100
$ErrorActionPreference='Stop'
$project=Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/invoke_vivado_tool.ps1"
$VivadoBin='P:/AMDDesignTools/2026.1/Vivado/bin'
$TimeoutSeconds=300
$value=$Frequency.ToString([Globalization.CultureInfo]::InvariantCulture)
$impl=(Get-Content "$project/build/stage8/reference.path").Trim()
$period=10.0
$cycle=[int][Math]::Round($period*1000)
$half=[int][Math]::Floor($cycle/2)
$run=(New-Item -ItemType Directory "$project/build/stage8/sdf-$value-$([guid]::NewGuid().ToString('N'))").FullName
$env:TEMP=$run
$env:TMP=$run
$env:XILINX_LOCAL_USER_DATA='NO'
$export=Invoke-Tool $run export vivado "-mode batch -source ""$PSScriptRoot/stage7_sdf.tcl"" -tclargs ""$impl/bridge_top_routed.dcp"""
if ($export -notmatch '(?m)^STAGE7_SDF_WRITTEN\r?$') {throw 'Missing timing-netlist export marker'}
$source=Get-Content "$project/verification/vivado/reset/tb_stage6br_timing.sv" -Raw
$edges=@'
    bit observe;
    always @(rst_n) $display("SDF_RST_EDGE %0.0f %b", $realtime / 1ps, rst_n);
    always @(dut.u_reset.release_pipe) $display("SDF_PIPE_EDGE %0.0f %b", $realtime / 1ps, dut.u_reset.release_pipe);
'@
$source.Replace('    bit observe;',$edges).Replace('    always #5 clk = ~clk;', "    localparam realtime PERIOD = $cycle * 1ps; localparam realtime HALF_LOW = $half * 1ps; always #(clk ? PERIOD-HALF_LOW : HALF_LOW) clk = ~clk;").Replace('#2430;','#(9*27*PERIOD);').Replace('#270;','#(27*PERIOD);').Replace('#10;','#(PERIOD);') |
    Set-Content "$run/tb_stage6br_timing.sv" -Encoding ASCII
$null=Invoke-Tool $run netlist xvlog "bridge_top_timesim.v ""$VivadoBin/../data/verilog/src/glbl.v"""
$null=Invoke-Tool $run bench xvlog '--sv tb_stage6br_timing.sv'
$results=foreach ($corner in 'max','min') {
    $elab=Invoke-Tool $run "annotate-$corner" xelab "work.tb_stage6br_timing work.glbl -L simprims_ver -L unisims_ver -L secureip -s timing_$corner -sdf$corner ""/tb_stage6br_timing/dut=bridge_top_timesim.sdf"""
    if ($elab -notmatch 'SDF backannotation was successful') {throw "Failed $corner backannotation"}
    $cases=@(@(0,-1),@(5000,-1))
    if ($corner -eq 'max') {$cases+=@(@(3750,-2),@(5000,1260),@(5000,8740))}
    else {$cases+=@(@(4250,-2),@(5000,0))}
    foreach ($case in $cases) {
        $phase,$assertion=$case
        $name="$corner-$phase-assert$assertion"
        $option=if ($assertion -eq -1) {' -testplusarg "ACTIVE_RESET"'} elseif ($assertion -ge 0) {" -testplusarg ""ASSERTION_PS=$assertion"""} else {''}
        $log=Invoke-Tool $run $name xsim "timing_$corner -onerror quit -runall -testplusarg ""PHASE_PS=$phase""$option"
        if ($log -notmatch '(?m)^STAGE6BR_TIMING_SMOKE_PASS\r?$' -or
            ($assertion -eq -1 -and $log -notmatch '(?m)^ACTIVE_RESET_PASS\r?$')) {throw "Failed timing smoke $name"}
        $violations=@($log -split '\r?\n' | Where-Object {$_ -match 'Timing violation in scope'})
        [pscustomobject]@{MHz=$Frequency;PeriodPs=$cycle;Corner=$corner;PhasePs=$phase;AssertionPhasePs=$assertion;Log="$name.log";TimingDiagnostics=$violations.Count;
            Diagnostics=($violations -join ' | ');PublicUnknownEvents=[regex]::Match($log,'PUBLIC_UNKNOWN_EVENTS=(\d+)').Groups[1].Value;FunctionalSmoke='PASS'}
    }
}
$results | Export-Csv -NoTypeInformation "$run/results.csv"
$run
