param([ValidateRange(1, 1800)][int]$TimeoutSeconds = 1800)
$ErrorActionPreference = 'Stop'
$VivadoBin = 'P:\AMDDesignTools\2026.1\Vivado\bin'
. "$PSScriptRoot/invoke_vivado_tool.ps1"
. "$PSScriptRoot/check_assertion_log.ps1"
. "$PSScriptRoot/check_unified_scenario_log.ps1"
$root = Split-Path $PSScriptRoot -Parent
$run = New-Item -ItemType Directory (Join-Path $root "build/stage4c/unified-$([guid]::NewGuid().ToString('N'))") -Force
Write-Host $run.FullName
$version = (& "$VivadoBin/vivado.bat" -version | Out-String)
$version | Set-Content "$run/version.log" -Encoding ASCII
if ($version -notmatch 'vivado v2026\.1' -or $version -notmatch 'SW Build 6511674') { throw 'Unexpected Vivado build' }
$xcrg = Invoke-Tool $run.FullName xcrg-version xcrg '-version'
if ($xcrg -notmatch 'Coverage Report Generator v2026\.1') { throw 'Unexpected XCRG release' }
$rtl = @(Get-ChildItem "$root/rtl" -Filter '*.sv' -File)
$evidence = Get-Content "$root/reports/stage4b/source_integrity.txt" -Raw
if ($rtl.Count -ne 11) { throw 'Unexpected modular source inventory' }
foreach ($file in $rtl) {
    $hash = (Get-FileHash -LiteralPath $file.FullName).Hash
    if ($evidence -notmatch ("(?m)^PASS rtl/" + [regex]::Escape($file.Name) + " $hash\r?$")) { throw "Source hash mismatch for $file" }
}
$rtl | Get-FileHash | Export-Csv "$run/rtl-hashes.csv" -NoTypeInformation
$tb = "$root/verification/vivado"
$paths = @($rtl.FullName) + @(
    "$tb/integration/tb_bridge_integrated.sv"
    "$tb/assertions/bridge_completion_checker.sv"
    "$tb/assertions/bridge_invariant_checker.sv"
    "$tb/assertions/bridge_assertions_vivado.sv"
)
$inputs = @($paths) + @(Get-ChildItem "$tb/integration/common" -Filter '*.svh' -File | ForEach-Object FullName)
$inputs | ForEach-Object { Get-FileHash -LiteralPath $_ } | Export-Csv "$run/source-hashes.csv" -NoTypeInformation
$sources = ($paths | ForEach-Object { '"{0}"' -f $_ }) -join ' '
$null = Invoke-Tool $run.FullName compile xvlog "--sv -d STAGE4C_UNIFIED -i ""$tb/integration/common"" $sources"
$elab = Invoke-Tool $run.FullName elaborate xelab 'work.tb_bridge_integrated -s unified -debug typical -cc_type sbct'
if ($elab -notmatch 'Built simulation snapshot unified') { throw 'Missing snapshot identity' }
$kernel = Get-Item -LiteralPath "$run/xsim.dir/unified/xsimk.exe"
$snapshotHash = (Get-FileHash -LiteralPath $kernel.FullName).Hash
$log = Invoke-Tool $run.FullName simulate xsim 'unified -runall -onerror quit'
$cases = @(Read-UnifiedScenarioLog $log)
$assertions = Read-AssertionLog $log -Rules
$db = "$run/xsim.codeCov/unified/xsim.CCInfo"
Assert-Stage4CoverageArtifact $db Database
$report = Invoke-Tool $run.FullName report xcrg '-cov_db_dir . -cov_db_name unified -report_dir native -report_format all -merge_dir report-copy -log native.log'
Assert-UnifiedNativeReportLog $report
foreach ($file in 'dashboard.txt','dashboard.html','modinfo.txt','modules.html') {
    if ((Get-Item -LiteralPath "$run/native/codeCoverageReport/$file").Length -eq 0) { throw "Empty report artifact $file" }
}
[ordered]@{
    cases = @($cases | ForEach-Object { @{ scenario=$_.Groups[1].Value; seed=[long]$_.Groups[2].Value; checks=[long]$_.Groups[3].Value; delivered=[long]$_.Groups[4].Value } })
    assertions = $assertions
    snapshotSha256 = $snapshotHash
    databaseSha256 = (Get-FileHash -LiteralPath $db).Hash
} | ConvertTo-Json -Depth 5 | Set-Content "$run/simulation_verdict.json" -Encoding UTF8

$native = "$run/native/codeCoverageReport"
& python -B "$PSScriptRoot/check_unified_coverage.py" $native "$run/native_instance_counts.csv"
if ($LASTEXITCODE) { throw 'DUT scope and native report accounting validation failed' }
& python -B "$PSScriptRoot/read_unified_toggle_items.py" $native $run.FullName
if ($LASTEXITCODE) { throw 'Directional toggle reconciliation failed' }
Write-Host 'Native diagnostic reports complete. Exact statement coverage remains blocked by the attribution audit.'
