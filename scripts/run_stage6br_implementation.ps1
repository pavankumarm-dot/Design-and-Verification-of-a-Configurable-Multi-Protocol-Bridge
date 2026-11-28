param([int]$TimeoutSeconds=900)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/invoke_vivado_tool.ps1"
$root=Split-Path $PSScriptRoot -Parent
$gate=Get-Content -LiteralPath "$root/reports/stage6br/rtl_gate.json" -Raw | ConvertFrom-Json
if ($gate.status -ne 'PASS') { throw 'RTL acceptance gate failed' }
$VivadoBin='P:/AMDDesignTools/2026.1/Vivado/bin'
$dir=(New-Item -ItemType Directory "$root/build/stage6br/implementation-$([guid]::NewGuid().ToString('N'))").FullName
Write-Output $dir
$env:TEMP=$dir
$env:TMP=$dir
$env:XILINX_LOCAL_USER_DATA='NO'
function Run-VivadoPhase([string]$Name,[string]$Tcl,[string]$ArgsText,[string]$Marker) {
    $timer=[Diagnostics.Stopwatch]::StartNew()
    $log=Invoke-Tool $dir $Name vivado "-mode batch -source ""$PSScriptRoot/$Tcl"" -tclargs $ArgsText"
    if ($log -notmatch "(?m)^$([regex]::Escape($Marker))\r?$") { throw "Missing $Name completion" }
    [pscustomobject]@{
        Phase=$Name
        Seconds=[math]::Round($timer.Elapsed.TotalSeconds,2)
        Warnings=[regex]::Matches($log,'(?m)^WARNING:').Count
        CriticalWarnings=[regex]::Matches($log,'(?m)^CRITICAL WARNING:').Count
        Errors=[regex]::Matches($log,'(?m)^ERROR:').Count
    } | Export-Csv "$dir/tool_phases.csv" -NoTypeInformation -Append
}
Run-VivadoPhase synth stage5_synthesis.tcl synth STAGE5_SYNTH_PASS
Run-VivadoPhase synth-reopen stage5_synthesis.tcl reports STAGE5_CHECKPOINT_AND_NETLIST_PASS
foreach ($item in @(
    @('validate','bridge_top_synth.dcp'),
    @('place','bridge_top_synth.dcp'),
    @('route','bridge_top_placed.dcp'),
    @('reports','bridge_top_routed.dcp')
)) {
    $phase,$checkpoint=$item
    if ($phase -eq 'reports') {
        $synth=(New-Item -ItemType Directory "$dir/synthesized").FullName
        Copy-Item "$dir/bridge_top_synth.dcp","$dir/rtl_port_inventory.csv" $synth
        Move-Item -LiteralPath "$dir/bridge_top_funcsim.v" -Destination $synth
    }
    Run-VivadoPhase $phase stage6_implementation.tcl "$phase ""$dir/$checkpoint"" reset_hardened" "STAGE6_PASS $phase"
}
python -B "$PSScriptRoot/check_stage6_implementation.py" $dir $dir
if ($LASTEXITCODE) { throw 'Routed timing or routing status failed' }
$reset=Import-Csv "$dir/downstream_reset_paths.csv"
if (!$reset -or ($reset | Where-Object { [double]$_.RecoverySlackNs -lt 0 -or [double]$_.RemovalSlackNs -lt 0 })) {
    throw 'Downstream reset timing failed'
}
Write-Output 'STAGE6BR_IMPLEMENTATION_PASS'
& python -B "$PSScriptRoot/report_stage6br_implementation.py" $dir "$root/reports/stage6br"
if ($LASTEXITCODE) { throw 'Implementation evidence validation failed' }
