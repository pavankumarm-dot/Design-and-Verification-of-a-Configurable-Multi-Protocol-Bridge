$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/invoke_vivado_tool.ps1"
$VivadoBin='P:/AMDDesignTools/2026.1/Vivado/bin'
$TimeoutSeconds=6
$source=Get-ChildItem "$root/build/stage7" -Directory -Filter 'activity-*' |
    Where-Object {Test-Path "$($_.FullName)/workload-0/activity.saif"} | Select-Object -First 1
if (!$source) {throw 'Run activity capture before the XSim timeout control'}
$run=(New-Item -ItemType Directory "$root/build/stage7/timeout-negative-$([guid]::NewGuid().ToString('N'))").FullName
$env:TEMP=$run
$env:TMP=$run
$env:XILINX_LOCAL_USER_DATA='NO'
Copy-Item "$($source.FullName)/xsim.dir" "$run/xsim.dir" -Recurse
@('puts STAGE7_TIMEOUT_TCL_ENTERED','after 12000','quit') | Set-Content "$run/wait.tcl" -Encoding ASCII
try {
    $null=Invoke-Tool $run timeout xsim 'stage7_activity -onerror quit -tclbatch wait.tcl'
    throw 'Timeout control completed successfully'
} catch {
    $status=Get-Content "$run/timeout.log.status.txt" -Raw
    if ($_.Exception.Message -notmatch 'timed out' -or $status -notmatch '(?m)^EXIT_CODE=TIMEOUT\r?$') {throw}
    if ($status -match 'UNAVAILABLE|CLEANUP_EXIT=[1-9]') {Start-Sleep -Seconds 8}
    if ((Get-Content "$run/timeout.log" -Raw) -notmatch '(?m)^STAGE7_TIMEOUT_TCL_ENTERED\r?$') {
        throw 'XSim failed to enter the timeout fixture'
    }
}
Add-Content "$root/reports/stage7/negative_controls.txt" 'PASS actual XSim Tcl run rejected by the process timeout'
$run

