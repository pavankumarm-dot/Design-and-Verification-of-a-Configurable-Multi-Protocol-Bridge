param([Parameter(Mandatory)][string]$Implementation,[Parameter(Mandatory)][string]$Smoke)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/invoke_vivado_tool.ps1"
$root=Split-Path $PSScriptRoot -Parent
$impl=(Resolve-Path -LiteralPath $Implementation).Path
$smokeLog=(Resolve-Path -LiteralPath $Smoke).Path
$dir=(New-Item -ItemType Directory "$root/build/stage6br/negative-$([guid]::NewGuid().ToString('N'))").FullName
Write-Output $dir
$env:TEMP=$dir
$env:TMP=$dir
$env:XILINX_LOCAL_USER_DATA='NO'
$VivadoBin='P:/AMDDesignTools/2026.1/Vivado/bin'
$TimeoutSeconds=120
$report=@()
function Confirm-Rejection([string]$Name,[scriptblock]$Run,[string]$Pattern) {
    $caught=$false
    try { $null=& $Run }
    catch { $caught=$true }
    if (!$caught -or (Get-Content -LiteralPath "$dir/$Name.log" -Raw) -notmatch $Pattern) {
        throw "Wrong negative-control outcome: $Name"
    }
    "PASS rejected $Name"
}
foreach ($kind in 'synth','routed') {
    $filename="invalid-$kind.dcp"
    'invalid checkpoint fixture' | Set-Content "$dir/$filename" -Encoding ASCII
    $report+=Confirm-Rejection "invalid-$kind" {
        Invoke-Tool $dir "invalid-$kind" vivado "-mode batch -source ""$PSScriptRoot/stage6_implementation.tcl"" -tclargs validate $filename"
    } '(?im)^ERROR:.*(?:checkpoint|invalid|corrupt|zip|archive)'
}
$glbl='P:/AMDDesignTools/2026.1/Vivado/data/verilog/src/glbl.v'
$bench="$root/verification/vivado/reset/tb_stage6br_timing.sv"
$null=Invoke-Tool $dir compile-netlist xvlog """$impl/bridge_top_timesim.v"" ""$glbl"""
$null=Invoke-Tool $dir compile-bench xvlog "--sv ""$bench"""
'invalid SDF fixture' | Set-Content "$dir/invalid.sdf" -Encoding ASCII
foreach ($name in 'missing','invalid') {
    $runName="sdf-$name"
    $command="work.tb_stage6br_timing work.glbl -L simprims_ver -L unisims_ver -L secureip -s $runName -sdfmax ""/tb_stage6br_timing/dut=$dir/$name.sdf"""
    $failed=$false
    try {
        $annotation=Invoke-Tool $dir $runName xelab $command
        $failed=$annotation -notmatch 'SDF backannotation was successful'
    } catch { $failed=$true }
    if (!$failed -or (Get-Content "$dir/$runName.log" -Raw) -notmatch '(?i)sdf') { throw "Accepted $runName" }
    $report+="PASS rejected $runName"
}
$annotation=Invoke-Tool $dir valid-annotation xelab "work.tb_stage6br_timing work.glbl -L simprims_ver -L unisims_ver -L secureip -s timeout_fixture -sdfmax ""/tb_stage6br_timing/dut=$impl/bridge_top_timesim.sdf"""
if ($annotation -notmatch 'SDF backannotation was successful') { throw 'Control snapshot did not annotate' }
'while {1} {after 1000}' | Set-Content "$dir/wait.tcl" -Encoding ASCII
$TimeoutSeconds=6
$report+=Confirm-Rejection 'tool-timeout' {
    Invoke-Tool $dir tool-timeout xsim 'timeout_fixture -tclbatch wait.tcl -onerror quit'
} '(?m)^EXIT_CODE=TIMEOUT\r?$'
$TimeoutSeconds=120
try {
    $null=& "$PSScriptRoot/run_stage5_post_simulation.ps1" -BuildStage stage6br -Design Netlist -SynthesisRun $impl -InjectMismatch
    throw 'Injected payload mismatch was accepted'
} catch {
    if ($_.Exception.Message -notmatch 'Netlist smoke-1 failed validation') {throw}
}
$report+='PASS actual XSim payload mismatch rejected by pin-level runner'
$report+=& python -B "$PSScriptRoot/test_stage6_negative.py" $impl $smokeLog "$dir/report-fixtures"
if ($LASTEXITCODE) { throw 'Report validator controls failed' }
$report+=& python -B "$PSScriptRoot/test_stage6br_reset_timing.py" $dir $smokeLog
if ($LASTEXITCODE) { throw 'Reset timing validator controls failed' }
$report | Set-Content "$root/reports/stage6br/runner_negative_controls.txt" -Encoding ASCII
$report
