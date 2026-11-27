param([ValidateRange(1, 1800)][int]$TimeoutSeconds = 120)
$ErrorActionPreference = 'Stop'
$VivadoBin = 'P:\AMDDesignTools\2026.1\Vivado\bin'
. "$PSScriptRoot/invoke_vivado_tool.ps1"
$root = Split-Path $PSScriptRoot -Parent
$parent = New-Item -ItemType Directory (Join-Path $root "build/stage4c/probes-$([guid]::NewGuid().ToString('N'))") -Force
Write-Host $parent.FullName

function New-Report($directory, $id, [string[]]$databases) {
    $inputs = ($databases | ForEach-Object { "-cov_db_dir . -cov_db_name $_" }) -join ' '
    $log = Invoke-Tool $directory "report-$id" xcrg "$inputs -report_dir report-$id -report_format all -merge_dir merge-$id -log native-$id.log"
    if ($log -notmatch 'Code Coverage Report Generation done' -or $log -match '(?im)license.*(?:reject|not available|required|fail)') {
        throw "Incomplete report for $id"
    }
    foreach ($name in 'dashboard.txt','dashboard.html','modules.html','modinfo.txt') {
        if ((Get-Item -LiteralPath "$directory/report-$id/codeCoverageReport/$name").Length -eq 0) {
            throw "Empty probe report $id/$name"
        }
    }
}

function Invoke-ProbeSimulation($directory, $id, $snapshot, $case) {
    $log = Invoke-Tool $directory "simulate-$id" xsim "$snapshot -runall -onerror quit -testplusarg ""CASE=$case"""
    if ($log -notmatch "(?m)^PROBE_PASS $case\r?$") { throw "Missing probe verdict for $id" }
}

$run = (New-Item -ItemType Directory "$parent/controlled").FullName
$source = "$root/verification/vivado/coverage/tb_stage4c_accounting_probe.sv"
Copy-Item -LiteralPath $source -Destination "$run/probe.sv"
$null = Invoke-Tool $run compile xvlog '--sv probe.sv'
$null = Invoke-Tool $run elaborate xelab 'work.tb_probe -s single -cc_type sbct'
$db = "$run/xsim.codeCov/single/xsim.CCInfo"
Copy-Item -LiteralPath $db -Destination "$run/pristine.CCInfo"
foreach ($case in 'low','high','all') {
    Copy-Item -LiteralPath "$run/pristine.CCInfo" -Destination $db
    Invoke-ProbeSimulation $run $case single $case
    $destination = New-Item -ItemType Directory "$run/xsim.codeCov/$case"
    Copy-Item -LiteralPath $db -Destination $destination.FullName
    New-Report $run $case @($case)
}
New-Report $run repeat @('low')
New-Report $run merged @('low','high')
$null = Invoke-Tool $run elaborate-alternate xelab 'work.tb_alternate -s alternate -cc_type sbct'
Invoke-ProbeSimulation $run alternate alternate high
New-Report $run alternate @('alternate')
New-Report $run mixed @('low','alternate')
$null = Invoke-Tool $run compile-double xvlog '--sv -d SECOND_INSTANCE probe.sv'
$null = Invoke-Tool $run elaborate-double xelab 'work.tb_probe -s double -cc_type sbct'
Invoke-ProbeSimulation $run double double high
New-Report $run double @('double')

$split = (New-Item -ItemType Directory "$parent/split").FullName
$original = 'if (select_bit && enable_bit) result <= 1;'
$text = [IO.File]::ReadAllText($source)
if ([regex]::Matches($text, [regex]::Escape($original)).Count -ne 1) { throw 'Missing split-line control anchor' }
[IO.File]::WriteAllText("$split/probe.sv", $text.Replace($original, "if (select_bit && enable_bit)`n      result <= 1;"))
$null = Invoke-Tool $split compile xvlog '--sv probe.sv'
$null = Invoke-Tool $split elaborate xelab 'work.tb_probe -s split -cc_type sbct'
Invoke-ProbeSimulation $split split split low
New-Report $split split @('split')
