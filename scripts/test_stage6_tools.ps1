param([int]$TimeoutSeconds=120)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/invoke_vivado_tool.ps1"
$root=Split-Path $PSScriptRoot -Parent
$VivadoBin='P:/AMDDesignTools/2026.1/Vivado/bin'
$run=(New-Item -ItemType Directory "$root/build/stage6/controls-$([guid]::NewGuid().ToString('N'))").FullName
$env:TEMP=$run
$env:TMP=$run
$env:XILINX_LOCAL_USER_DATA='NO'
$impl="$root/build/stage6/implementation"
try {
    $null=Invoke-Tool $run missing-checkpoint vivado "-mode batch -source ""$PSScriptRoot/stage6_implementation.tcl"" -tclargs reports missing.dcp"
    throw 'Invalid checkpoint accepted'
} catch {
    if((Get-Content "$run/missing-checkpoint.log" -Raw) -notmatch '(?im)^ERROR:.*(?:missing\.dcp|checkpoint)'){throw}
    'PASS missing routed checkpoint rejected by Vivado'
}
try {
    $null=& "$PSScriptRoot/run_stage5_post_simulation.ps1" -BuildStage stage6 -Design Netlist -SynthesisRun $impl -InjectMismatch
    throw 'Injected mismatch accepted'
} catch {
    if($_.Exception.Message -notmatch 'Netlist smoke-1 failed validation'){throw}
    'PASS injected expected-payload mismatch rejected in routed XSim'
}
