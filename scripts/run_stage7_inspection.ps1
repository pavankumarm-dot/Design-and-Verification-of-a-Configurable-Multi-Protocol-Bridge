param([double[]]$Frequency=@(100,125,140,145,150))
$ErrorActionPreference='Stop'
$project=Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/invoke_vivado_tool.ps1"
$VivadoBin='P:/AMDDesignTools/2026.1/Vivado/bin'
$TimeoutSeconds=300
foreach ($point in $Frequency) {
    $value=$point.ToString([Globalization.CultureInfo]::InvariantCulture)
    if ($point -eq 100) {
        $row=Import-Csv "$project/reports/stage6br/artifact_manifest.csv" | Where-Object RelativePath -Match '/bridge_top_routed\.dcp$'
        $dcp=Join-Path $project $row.RelativePath
        $dir="$project/build/stage7/reference-100"
    } else {
        $dir="$project/build/stage7/implement-$value"
        $dcp="$dir/bridge_top_routed.dcp"
    }
    $env:TEMP=$dir
    $env:TMP=$dir
    $env:XILINX_LOCAL_USER_DATA='NO'
    $log=Invoke-Tool $dir inspection vivado "-mode batch -source ""$PSScriptRoot/stage7_inspect.tcl"" -tclargs ""$dcp"""
    if ($log -notmatch '(?m)^STAGE7_INSPECTION_COMPLETE\r?$') {throw "Missing inspection completion at $value MHz"}
    if ($point -eq 100) {
        $probe=(New-Item -ItemType Directory -Force "$project/build/stage7/capabilities").FullName
        $log=Invoke-Tool $probe vivado-capabilities vivado "-mode batch -source ""$PSScriptRoot/stage7_capabilities.tcl"" -tclargs ""$dcp"""
        if ($log -notmatch '(?m)^STAGE7_CAPABILITIES_COMPLETE\r?$') {throw 'Incomplete Vivado capability probe'}
    }
}
