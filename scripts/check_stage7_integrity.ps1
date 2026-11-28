param([switch]$Final)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$git=(Get-Command git.exe -ErrorAction SilentlyContinue).Source
if (!$git) {$git='C:/Program Files/Git/cmd/git.exe'}
$stage='reports/stage7'
Push-Location $root
try {
    $refs=@(& $git rev-parse HEAD main origin/main origin/vivado-migration)
    $branch=& $git branch --show-current
    if ($branch -ne 'vivado-migration' -or $refs[0] -ne '02d36cc8453cfc75adf0ab21d4f61b023c61a873' -or
        $refs[0] -ne $refs[3] -or $refs[1] -ne '00fda40e2ed46513d2e6a24807742ac4578cd5f4' -or
        $refs[1] -ne $refs[2]) {throw 'Stage 6B-R revision or preserved Git references differ'}
    $status=@(& $git --no-optional-locks status --porcelain=v1 --branch --untracked-files=all)
    $paths=@(Get-ChildItem -File -Filter *.sv)+@(Get-ChildItem rtl,constraints -Recurse -File)
    $hashes=@($paths | Get-FileHash | ForEach-Object {"$($_.Hash)  $($_.Path.Substring($root.Length+1))"})
    if (!$Final -and $status.Count -ne 1) {throw 'Starting working tree must be clean'}
    if ($Final) {
        $record=@(Get-Content "$stage/starting_state.txt" | Where-Object {$_ -match '^[0-9A-F]{64}  '})
        if (Compare-Object $record $hashes) {throw 'Original source or constraint hash changed'}
    }
    $history=@(Get-ChildItem reports -Directory | Where-Object Name -ne 'stage7' | ForEach-Object {"reports/$($_.Name)"})
    & $git diff --quiet HEAD -- $history rtl constraints '*.sv' ':!verification/vivado/performance'
    if ($LASTEXITCODE -or (& $git ls-files --others --exclude-standard -- $history rtl constraints)) {
        throw 'Historical reports, RTL or constraints changed'
    }
    $groups=[ordered]@{
        coverage=@(Import-Csv reports/stage4/coverage_database_manifest.csv)
        stage4b=@(Import-Csv reports/stage4b/artifact_manifest.csv)
        stage4c=@(Import-Csv reports/stage4c/artifact_manifest.csv)
        stage5=@(Import-Csv reports/stage5/artifact_manifest.csv | Where-Object Path -Match 'bridge_top.*(dcp|\.v)$')
        stage6=@(Import-Csv reports/stage6/artifact_manifest.csv | Where-Object Path -Match '^build/stage6/implementation/bridge_top.*(dcp|\.v|sdf)$')
        stage6br=@(Import-Csv reports/stage6br/artifact_manifest.csv | Where-Object RelativePath -Match '/implementation-[^/]+/.*\.(dcp|v|sdf)$')
    }
    if ($groups.coverage.Count -ne 29) {throw 'Expected 29 historical coverage databases'}
    $artifact=@("Historical tracked report trees match HEAD $($refs[0]).")
    foreach ($group in $groups.Keys) {
        foreach ($row in $groups[$group]) {
            $path=if ($row.DatabasePath) {$row.DatabasePath} elseif ($row.RelativePath) {$row.RelativePath} else {$row.Path}
            if ((Get-Item -LiteralPath $path).Length -ne [long]$row.Bytes -or
                (Get-FileHash -LiteralPath $path).Hash -ne $row.SHA256) {throw "Historical artifact changed: $path"}
        }
        $artifact+="PASS $group $($groups[$group].Count) SHA-256 hashes and sizes"
    }
    if ($Final) {
        foreach ($file in 'a.dcp','a.sdf','a.saif','a.vcd','xsim.dir/a.wdb','cache/a') {
            & $git check-ignore -q -- "build/stage7/$file"
            if ($LASTEXITCODE) {throw "Generated artifact not ignored: $file"}
        }
        & $git -c core.safecrlf=false diff --check
        if ($LASTEXITCODE) {throw 'Git whitespace check failed'}
        $artifact+$hashes+@('PASS original root and production SHA-256 inventory, reference constraints, Git references and ignore rules.',
            'No commit or push performed by Stage 7. No bitstream or license file included in Stage 7 evidence.') |
            Set-Content "$stage/source_integrity.txt" -Encoding ASCII
        @("HEAD $($refs[0])","main $($refs[1])","origin/main $($refs[2])","origin/vivado-migration $($refs[3])")+$status |
            Set-Content "$stage/final_git_status.txt" -Encoding ASCII
    } else {
        New-Item -ItemType Directory -Force build/stage7,$stage,verification/vivado/performance | Out-Null
        $artifact | Set-Content "$stage/baseline_artifact_integrity.txt" -Encoding ASCII
        $state=@("Branch: $branch","HEAD: $($refs[0])","main: $($refs[1])","origin/main: $($refs[2])",
            "origin/vivado-migration: $($refs[3])","Initial working tree clean",
            "P drive available bytes: $([IO.DriveInfo]::new('P').AvailableFreeSpace)")
        Push-Location build/stage7
        try {
            $bin='P:/AMDDesignTools/2026.1/Vivado/bin'
            $env:XILINX_LOCAL_USER_DATA='NO'
            $state+=& "$bin/vivado.bat" -version
            $state+=& "$bin/xsim.bat" -version
        } finally {Pop-Location}
        $state+$hashes | Set-Content "$stage/starting_state.txt" -Encoding ASCII
    }
} finally {Pop-Location}
