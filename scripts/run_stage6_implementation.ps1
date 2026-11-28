param([Parameter(Mandatory)][ValidateSet('validate','place','route','reports')][string]$Phase,
      [ValidateRange(1,1800)][int]$TimeoutSeconds=600)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/invoke_vivado_tool.ps1"
$VivadoBin='P:/AMDDesignTools/2026.1/Vivado/bin'
$root=Split-Path $PSScriptRoot -Parent
$run=(New-Item -ItemType Directory "$root/build/stage6/implementation" -Force).FullName
$env:XILINX_LOCAL_USER_DATA='NO'
$env:TEMP=$run
$env:TMP=$run
$manifest=@(Import-Csv "$root/reports/stage5/artifact_manifest.csv" | Where-Object Path -like '*/bridge_top_synth.dcp')
if($manifest.Count -ne 1){throw 'Missing or ambiguous Stage 5 checkpoint'}
$input=Join-Path $root $manifest[0].Path
if((Get-Item -LiteralPath $input).Length -ne [long]$manifest[0].Bytes -or (Get-FileHash $input).Hash -ne $manifest[0].SHA256){throw 'Stage 5 checkpoint mismatch'}
if($Phase -ne 'validate' -and !(Test-Path "$run/validated.json")){throw 'Checkpoint validation required'}
if($Phase -eq 'route'){$input="$run/bridge_top_placed.dcp"}
if($Phase -eq 'reports'){$input="$run/bridge_top_routed.dcp"}
if((Get-Item -LiteralPath $input).Length -le 0){throw 'Empty input checkpoint'}
$start=Get-Date
$tcl="$PSScriptRoot/stage6_implementation.tcl"
$log=Invoke-Tool $run $Phase vivado "-mode batch -source ""$tcl"" -tclargs $Phase ""$input"""
if($log -notmatch "(?m)^STAGE6_PASS $Phase\r?$"){throw "Missing completion: $Phase"}
if($Phase -eq 'validate'){
    $delta=Compare-Object (Get-Content "$root/reports/stage5/rtl_port_inventory.csv") (Get-Content "$run/rtl_port_inventory.csv")
    if($delta){throw 'Different checkpoint port inventory'}
    @{checkpoint=$manifest[0].Path;sha256=$manifest[0].SHA256} | ConvertTo-Json | Set-Content "$run/validated.json"
}
"$Phase,$($start.ToString('o')),$((Get-Date).ToString('o')),$([math]::Round(((Get-Date)-$start).TotalSeconds,3))" | Add-Content "$run/runtime.csv"
