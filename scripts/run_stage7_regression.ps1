$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
Push-Location $root
try {
    $row=Import-Csv reports/stage6br/artifact_manifest.csv | Where-Object RelativePath -Match '/bridge_top_routed\.dcp$'
    $impl=Split-Path (Join-Path $root $row.RelativePath)
    $run=(New-Item -ItemType Directory "$root/build/stage7/regression-$([guid]::NewGuid().ToString('N'))").FullName
    $runner="$PSScriptRoot/run_stage5_post_simulation.ps1"
    $jobs=@{}
    foreach ($name in 'rtl','synthesized','routed') {
        $design=if ($name -eq 'rtl') {'RTL'} else {'Netlist'}
        $directory=if ($name -eq 'routed') {$impl} else {"$impl/synthesized"}
        $jobs[$name]=Start-Job -ArgumentList $root,$runner,$design,$directory -ScriptBlock {
            param($root,$runner,$design,$directory)
            Set-Location $root
            & $runner -BuildStage stage7 -Design $design -SynthesisRun $directory -Cases smoke,exhaustive,matrix,burst,fifo,modes,arbitration,errors,reset,maximum,random
        }
    }
    $paths=@{}
    foreach ($name in $jobs.Keys) {
        $messages=@(Receive-Job $jobs[$name] -Wait -ErrorAction Continue 2>&1)
        $messages | Out-File "$run/$name.log"
        $path=$messages | Where-Object {$_ -is [string] -and $_ -like "$root\build\stage7\post-*"} | Select-Object -First 1
        if ($jobs[$name].State -ne 'Completed' -or !$path -or !(Test-Path "$path/validated_cases.jsonl")) {
            throw "Missing validated $name regression in $run"
        }
        $paths[$name]=$path
    }
    python -B scripts/compare_stage6br_results.py $paths.rtl $paths.synthesized $paths.routed "$run/comparison" "$root/reports/stage7"
    if ($LASTEXITCODE) {throw 'Decoded regression comparison failed'}
} finally {Pop-Location}
