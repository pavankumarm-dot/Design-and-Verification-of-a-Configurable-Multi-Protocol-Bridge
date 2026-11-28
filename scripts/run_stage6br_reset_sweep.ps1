param(
    [string]$Implementation = 'build/stage6/implementation',
    [ValidateSet('baseline','corrected')][string]$Revision = 'baseline',
    [ValidateSet('min','max')][string]$Corner = 'max',
    [int]$TimeoutSeconds = 120,
    [int]$Shard = 0,
    [int]$Shards = 1
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/invoke_vivado_tool.ps1"
$root = Split-Path $PSScriptRoot -Parent
$source = (Resolve-Path -LiteralPath $Implementation).Path
$VivadoBin = 'P:/AMDDesignTools/2026.1/Vivado/bin'
$dir = (New-Item -ItemType Directory -Path "$root/build/stage6br/$Revision-$Corner-$([guid]::NewGuid().ToString('N'))").FullName
Write-Output $dir
$env:TEMP = $dir
$env:TMP = $dir
$env:XILINX_LOCAL_USER_DATA = 'NO'
$glbl = 'P:/AMDDesignTools/2026.1/Vivado/data/verilog/src/glbl.v'
$bench = "$root/verification/vivado/reset/tb_stage6br_timing.sv"
$null = Invoke-Tool $dir netlist xvlog """$source/bridge_top_timesim.v"" ""$glbl"""
$null = Invoke-Tool $dir bench xvlog "--sv ""$bench"""
$elab = Invoke-Tool $dir annotate xelab "work.tb_stage6br_timing work.glbl -L simprims_ver -L unisims_ver -L secureip -s routed_timing -sdf$Corner ""/tb_stage6br_timing/dut=$source/bridge_top_timesim.sdf"""
if ($elab -notmatch 'SDF backannotation was successful') { throw 'No successful SDF backannotation' }

function Measure-Phase([int]$Phase, [int]$Assertion = -1) {
    $name = "phase-$Phase-assert-$Assertion"
    $argsText = "routed_timing -onerror quit -runall -testplusarg ""PHASE_PS=$Phase"" -testplusarg ""ASSERTION_PS=$Assertion"""
    $errorText = ''
    try { $log = Invoke-Tool $dir $name xsim $argsText }
    catch {
        $errorText = $_.Exception.Message
        $log = Get-Content -LiteralPath "$dir/$name.log" -Raw -ErrorAction SilentlyContinue
    }
    $violations = @($log -split '\r?\n' | Where-Object { $_ -match 'Timing violation in scope' })
    $instances = @($violations | ForEach-Object {
        if ($_ -match 'in scope /tb_stage6br_timing/dut/(.+?)/TChk') { $Matches[1] }
    } | Sort-Object -Unique)
    $release = [regex]::Match($log, '(?m)^RESET_RELEASE_PS=(\d+)').Groups[1].Value
    $unknown = [regex]::Match($log, '(?m)^PUBLIC_UNKNOWN_EVENTS=(\d+)').Groups[1].Value
    $pass = !$errorText -and $release -eq [string](300000 + $Phase) -and $unknown -ne '' -and
        $log -match '(?m)^STAGE6BR_TIMING_SMOKE_PASS\r?$' -and $log -match '(?m)^\$finish called'
    [pscustomobject]@{
        PhasePs = $Phase
        ReleasePs = $release
        AssertionPhasePs = $Assertion
        Corner = $Corner
        Violations = $violations.Count
        Recovery = @($violations | Where-Object { $_ -match '\$recovery violation' }).Count
        Removal = @($violations | Where-Object { $_ -match '\$removal violation' }).Count
        Instances = $instances -join ';'
        PublicUnknownEvents = $unknown
        ResetRecoveryAndConfigurationSmokePass = $pass
        RunnerError = $errorText
    }
}
if ($Revision -eq 'baseline') {
    if ($Shard -ne 0 -or $Shards -ne 1) { throw 'Baseline fine sampling requires a complete coarse pass' }
    $rows = @(for ($phase = 0; $phase -lt 10000; $phase += 250) { Measure-Phase $phase })
    $rows | Export-Csv "$dir/coarse.csv" -NoTypeInformation
    $fine = @(for ($index = 0; $index -lt $rows.Count; $index++) {
        $next = ($index + 1) % $rows.Count
        if ($rows[$index].Instances -ne $rows[$next].Instances) {
            for ($step = 50; $step -lt 250; $step += 50) { Measure-Phase ($rows[$index].PhasePs + $step) }
        }
    })
    $assertions = @(foreach ($phase in 0, 1260, 5000, 8740) { Measure-Phase 5000 $phase })
    $results = @($rows + $fine + $assertions | Sort-Object {[int]$_.PhasePs}, {[int]$_.AssertionPhasePs})
} else {
    if ($Shards -lt 1 -or $Shard -lt 0 -or $Shard -ge $Shards) { throw 'Invalid sweep partition' }
    $baseline = @(Import-Csv "$root/reports/stage6br/baseline_reset_phase_sweep.csv")
    $results = @(for ($index = $Shard; $index -lt $baseline.Count; $index += $Shards) {
        $row = $baseline[$index]
        Measure-Phase ([int]$row.PhasePs) ([int]$row.AssertionPhasePs)
    })
}
$results | Export-Csv "$dir/results.csv" -NoTypeInformation
if ($Revision -eq 'corrected' -and $Shard -eq 0) {
    $active = Invoke-Tool $dir active-reset xsim 'routed_timing -onerror quit -runall -testplusarg "PHASE_PS=0" -testplusarg ACTIVE_RESET'
    if ($active -notmatch '(?m)^ACTIVE_RESET_PASS\r?$' -or $active -notmatch '(?m)^STAGE6BR_TIMING_SMOKE_PASS\r?$' -or
        $active -notmatch '(?m)^\$finish called' -or $active -match '(?m)Timing violation in scope /tb_stage6br_timing/dut/(?!u_reset/)') {
        throw "Active routed reset test failed. See $dir/active-reset.log"
    }
}
if ($Revision -eq 'baseline' -and $Corner -eq 'max') {
    $results | Export-Csv "$root/reports/stage6br/baseline_reset_phase_sweep.csv" -NoTypeInformation
}
if (@($results | Where-Object { !$_.ResetRecoveryAndConfigurationSmokePass }).Count) { throw "Some smoke cases failed. See $dir/results.csv" }
