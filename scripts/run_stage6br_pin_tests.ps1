param([Parameter(Mandatory)][string]$Implementation)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$impl=(Resolve-Path -LiteralPath $Implementation).Path
$run=(New-Item -ItemType Directory "$root/build/stage6br/pin-$([guid]::NewGuid().ToString('N'))").FullName
Write-Output $run
$jobs=@{
    rtl=@('RTL',"$impl/synthesized")
    synthesized=@('Netlist',"$impl/synthesized")
    routed=@('Netlist',$impl)
}
$runner="$PSScriptRoot/run_stage5_post_simulation.ps1"
$active=@{}
foreach ($name in $jobs.Keys) {
    $design,$directory=$jobs[$name]
    $active[$name]=Start-Job -ArgumentList $runner,$design,$directory -ScriptBlock {
        param($runner,$design,$directory)
        & $runner -BuildStage stage6br -Design $design -SynthesisRun $directory -Cases smoke,exhaustive,matrix,burst,fifo,modes,arbitration,errors,reset,maximum,random
    }
}
$directories=@{}
foreach ($name in $active.Keys) {
    $messages=@(Receive-Job $active[$name] -Wait -ErrorAction Continue 2>&1)
    $messages | Out-File "$run/$name.log"
    $directory=$messages | Where-Object { $_ -is [string] -and $_ -like "$root\build\stage6br\post-*" } | Select-Object -First 1
    if ($active[$name].State -ne 'Completed' -or !$directory -or !(Test-Path -LiteralPath "$directory/validated_cases.jsonl")) {
        throw "Failed $name pin-level regression. See $run/$name.log"
    }
    $directories[$name]=$directory
    $directory | Set-Content "$run/$name.path" -Encoding ASCII
}
& python -B "$PSScriptRoot/compare_stage6br_results.py" $directories.rtl $directories.synthesized $directories.routed "$run/comparison" "$root/reports/stage6br"
if ($LASTEXITCODE) { throw 'Functional comparison failed' }
