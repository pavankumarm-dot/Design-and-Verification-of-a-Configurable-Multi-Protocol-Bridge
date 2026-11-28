param(
    [ValidateSet('reference','fixed','implement')][string]$Mode='reference',
    [double[]]$Frequency=@(100)
)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/invoke_vivado_tool.ps1"
$VivadoBin='P:/AMDDesignTools/2026.1/Vivado/bin'
$TimeoutSeconds=900
$invariant=[Globalization.CultureInfo]::InvariantCulture
Push-Location $root
try {
    $manifest=@(Import-Csv reports/stage6br/artifact_manifest.csv | Where-Object RelativePath -Match '/bridge_top_routed\.dcp$')
    if ($manifest.Count -ne 1) {throw 'Expected one original routed checkpoint'}
    $checkpoint=Join-Path $root $manifest[0].RelativePath
    if (!(Test-Path -LiteralPath $checkpoint -PathType Leaf) -or
        (Get-Item -LiteralPath $checkpoint).Length -ne [long]$manifest[0].Bytes -or
        (Get-FileHash -LiteralPath $checkpoint).Hash -ne $manifest[0].SHA256) {
        throw 'Original routed checkpoint failed manifest validation'
    }
    if ($Mode -eq 'reference') {
        $physical=(New-Item -ItemType Directory -Force "$root/build/stage7/reference").FullName
        $env:TEMP=$physical
        $env:TMP=$physical
        $env:XILINX_LOCAL_USER_DATA='NO'
        $log=Invoke-Tool $physical routed-reference vivado "-mode batch -source ""$PSScriptRoot/stage6_implementation.tcl"" -tclargs reports ""$checkpoint"" reset_hardened"
        if ($log -notmatch '(?m)^STAGE6_PASS reports\r?$') {throw 'Incomplete reference physical evidence'}
    }
    foreach ($point in $Frequency) {
        $value=$point.ToString($invariant)
        $dir=(New-Item -ItemType Directory -Force "$root/build/stage7/$Mode-$value").FullName
        $env:TEMP=$dir
        $env:TMP=$dir
        $env:XILINX_LOCAL_USER_DATA='NO'
        $timer=[Diagnostics.Stopwatch]::StartNew()
        $log=Invoke-Tool $dir timing vivado "-mode batch -source ""$PSScriptRoot/stage7_timing.tcl"" -tclargs $Mode ""$checkpoint"" $value"
        if ($log -notmatch "(?m)^$([regex]::Escape("STAGE7_COMPLETE $Mode $value"))\r?$") {
            throw "Missing completion marker for $Mode $value"
        }
        $timer.Elapsed.TotalSeconds.ToString($invariant) | Set-Content "$dir/runtime_seconds.txt" -Encoding ASCII
    }
} finally {Pop-Location}
