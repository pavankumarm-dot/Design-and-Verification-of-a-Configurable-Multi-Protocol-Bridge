$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'check_xsim_log.ps1')
$fixtures = Join-Path (Split-Path $PSScriptRoot -Parent) 'reports/stage0'
$pass = Get-Content (Join-Path $fixtures 'simulation-seed1.log') -Raw
$negative = Get-Content (Join-Path $fixtures 'simulation-negative-control.log') -Raw
$usage = Get-Content (Join-Path $fixtures 'xsim-plusarg-unquoted.log') -Raw

function Assert-Verdict([string]$Name, [string]$InputLog, [bool]$ShouldPass, [switch]$NegativeControl) {
    $reason = $null
    try { $null = Read-XsimVerdict $InputLog 1 -NegativeControl:$NegativeControl }
    catch { $reason = $_.Exception.Message }
    if (($null -eq $reason) -ne $ShouldPass) { throw "$Name unexpected verdict: $reason" }
    if ($reason) { Write-Output "PASS $Name (rejected: $reason)" }
    else { Write-Output "PASS $Name (accepted)" }
}

Assert-Verdict 'valid passing log' $pass $true
Assert-Verdict 'missing terminal verdict' ($pass -replace '(?m)^TEST PASSED:.*$', '') $false
Assert-Verdict 'missing simulator completion' ($pass -replace '(?m)^\$finish.*$', '') $false
Assert-Verdict 'usage output with zero exit' $usage $false
Assert-Verdict 'watchdog timeout' ($pass + [Environment]::NewLine + 'FAIL: global watchdog timeout') $false
Assert-Verdict 'scoreboard mismatch' ($pass.Replace('obs=00 : PASS', 'obs=01 : FAIL')) $false
Assert-Verdict 'missing transaction' ($pass.Replace('missing=0', 'missing=1')) $false
Assert-Verdict 'duplicate transaction' ($pass.Replace('unexpected/duplicate=0', 'unexpected/duplicate=1')) $false
Assert-Verdict 'duplicate scoreboard ID' ($pass.Replace('[SCB] #2 mode=', '[SCB] #1 mode=')) $false
Assert-Verdict 'incorrect seed' ($pass.Replace('Random seed = 1', 'Random seed = 7')) $false
Assert-Verdict 'missing assertion evidence' ($pass -replace '(?m)^A4\s+.*$', '') $false
Assert-Verdict 'incomplete coverage' ($pass.Replace('100.00 %   (55 bins', '98.18 %   (55 bins')) $false
Assert-Verdict 'unexpected production assertion failure' ($pass.Replace('total assertion failures = 0', 'total assertion failures = 1')) $false
Assert-Verdict 'unexpected raw assertion diagnostic' ($negative.Replace('Line:78', 'Line:81')) $false -NegativeControl
Assert-Verdict 'correct negative control' $negative $true -NegativeControl
Assert-Verdict 'negative control with no failures' $pass $false -NegativeControl
Assert-Verdict 'negative control in a normal run' $negative $false
