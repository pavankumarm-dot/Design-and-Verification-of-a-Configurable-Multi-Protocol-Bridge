param([Parameter(Mandatory)][string]$Implementation)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$git=(Get-Command git.exe -ErrorAction SilentlyContinue).Source
if (!$git) {$git='C:/Program Files/Git/cmd/git.exe'}
Push-Location $root
try {
    $dir='reports/stage6br'
    $refs=& $git rev-parse HEAD main origin/main origin/vivado-migration
    $branch=& $git branch --show-current
    if ($branch -ne 'vivado-migration' -or $refs[0] -ne $refs[3] -or $refs[0] -notmatch '^5b13547' -or
        $refs[1] -ne $refs[2] -or $refs[1] -notmatch '^00fda40') {throw 'Git reference integrity failed'}
    $staged=@(& $git diff --cached --name-only)
    if ($staged.Count) {throw 'Unexpected staged changes'}
    $expected=(Import-Csv "$dir/baseline_source_hashes.csv")
    $sourceSummary=foreach ($row in $expected) {
        if ($row.Path -eq 'rtl/bridge_top.sv') {continue}
        if ((Get-FileHash -LiteralPath $row.Path).Hash -ne $row.SHA256) {throw "Source changed: $($row.Path)"}
        "PASS $($row.Path) $($row.SHA256)"
    }
    $changed=@(& $git diff --name-only HEAD -- rtl/)
    $new=@(& $git ls-files --others --exclude-standard -- rtl/)
    if ($changed.Count -ne 1 -or $changed[0] -ne 'rtl/bridge_top.sv' -or
        $new.Count -ne 1 -or $new[0] -ne 'rtl/reset_synchronizer.sv') {throw 'Unexpected production RTL changes'}
    $historical=Get-ChildItem reports -Directory | Where-Object Name -ne 'stage6br'
    foreach ($tree in $historical) {
        & $git diff --quiet HEAD -- "reports/$($tree.Name)"
        if ($LASTEXITCODE -or (& $git ls-files --others --exclude-standard -- "reports/$($tree.Name)")) {
            throw "Historical report tree changed: $($tree.Name)"
        }
    }
    $families=[ordered]@{
        coverage=@(Import-Csv reports/stage4/coverage_database_manifest.csv)
        stage4b=@(Import-Csv reports/stage4b/artifact_manifest.csv)
        stage4c=@(Import-Csv reports/stage4c/artifact_manifest.csv)
        stage5=@(Import-Csv reports/stage5/artifact_manifest.csv | Where-Object Path -Match 'bridge_top.*(dcp|\.v)$')
        stage6=@(Import-Csv reports/stage6/artifact_manifest.csv | Where-Object Path -Match '^build/stage6/implementation/bridge_top.*(dcp|\.v|sdf)$')
    }
    $artifactSummary=foreach ($family in $families.Keys) {
        foreach ($row in $families[$family]) {
            $path=if ($row.DatabasePath) {$row.DatabasePath} else {$row.Path}
            if ((Get-Item -LiteralPath $path).Length -ne [long]$row.Bytes -or
                (Get-FileHash -LiteralPath $path).Hash -ne $row.SHA256) {throw "Historical artifact changed: $path"}
        }
        "PASS $family $($families[$family].Count) artifact sizes and SHA-256"
    }
    $impl=(Resolve-Path -LiteralPath $Implementation).Path
    $original=Import-Csv reports/stage6/port_timing_classification.csv
    $corrected=Import-Csv "$impl/rtl_port_inventory.csv"
    if ($original.Count -ne 55 -or $corrected.Count -ne 55) {throw 'Port inventory mismatch'}
    if (Compare-Object @($original | ForEach-Object {"$($_.Bit),$($_.Direction)"}) @($corrected | ForEach-Object {"$($_.Port),$($_.Direction)"})) {
        throw 'Corrected top-level bits differ from preserved Stage 6'
    }
    & python -B scripts/check_stage5_netlist_ports.py $impl
    if ($LASTEXITCODE) {throw 'Netlist port inventory mismatch'}
    foreach ($file in 'bridge_top_synth.dcp','bridge_top_routed.dcp','bridge_top_timesim.v','bridge_top_timesim.sdf') {
        $relative=(Join-Path $impl $file).Substring($root.Length+1)
        & $git check-ignore -q -- $relative
        if ($LASTEXITCODE) {throw "Generated artifact is not ignored: $relative"}
    }
    & $git -c core.safecrlf=false diff --check
    if ($LASTEXITCODE) {throw 'Whitespace check failed'}
    @('Original root and unaffected modular sources verified against the starting SHA-256 inventory.') +
        $sourceSummary + $artifactSummary +
        @('Historical report trees match starting HEAD.',
          'Only modified production source: rtl/bridge_top.sv (reset instantiation and nine reset connections).',
          'Only added production source: rtl/reset_synchronizer.sv.',
          '55 routed functional netlist port bits verified. Large implementation artifacts ignored.',
          'No staged files, license files, automated commit or push. Git diff --check passed.') |
        Set-Content "$dir/source_integrity.txt" -Encoding ASCII
    @("HEAD $($refs[0])","main $($refs[1])","origin/main $($refs[2])","origin/vivado-migration $($refs[3])") +
       @(& $git --no-optional-locks status --porcelain=v1 --branch --untracked-files=all) |
        Set-Content "$dir/final_git_status.txt" -Encoding ASCII
} finally {
    Pop-Location
}
