param(
    [ValidateSet('Both','Baseline','Modular')][string]$Configuration = 'Both',
    [uint32[]]$Seeds = @(1, 7),
    [ValidateRange(1, 1800)][int]$TimeoutSeconds = 120,
    [string]$VivadoBin = $env:BRIDGE_VIVADO_BIN
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'check_xsim_log.ps1')
if (!$VivadoBin) { $VivadoBin = 'P:\AMDDesignTools\2026.1\Vivado\bin' }
$root = Split-Path $PSScriptRoot -Parent
$run = Join-Path $root "build/stage1/run-$([guid]::NewGuid().ToString('N'))"
New-Item -ItemType Directory -Path $run -Force | Out-Null

function Invoke-Tool([string]$Directory, [string]$Name, [string]$Tool, [string]$Arguments) {
    $launcher = Join-Path $VivadoBin "$Tool.bat"
    if (!(Test-Path -LiteralPath $launcher -PathType Leaf)) { throw "Missing launcher: $launcher" }
    $log = Join-Path $Directory "$Name.log"
    $command = Join-Path $Directory "$Name.cmd"
    @('@echo off', "call ""$launcher"" $Arguments > ""$log"" 2>&1", 'exit /b %errorlevel%') |
        Set-Content -LiteralPath $command -Encoding ASCII
    $process = Start-Process $env:ComSpec -ArgumentList "/d /c call ""$command""" -WorkingDirectory $Directory -WindowStyle Hidden -PassThru
    if (!$process.WaitForExit($TimeoutSeconds * 1000)) {
        & taskkill.exe /PID $process.Id /T /F 2>&1 | Out-Null
        Add-Content -LiteralPath $log 'EXIT_CODE=TIMEOUT'
        throw "$Name timed out after $TimeoutSeconds seconds. See $log"
    }
    $code = $process.ExitCode
    Add-Content -LiteralPath $log "EXIT_CODE=$code"
    if ($code -ne 0) { throw "$Name exited $code. See $log" }
    $content = Get-Content -LiteralPath $log -Raw
    if ($content -match '(?m)^\s*(?:ERROR:|FATAL:|Usage:|Expected a switch)') { throw "$Name emitted an error. See $log" }
    $content
}

try {
    $VivadoBin = (Resolve-Path -LiteralPath $VivadoBin).Path
    if (!$Seeds.Count -or @($Seeds | Sort-Object -Unique).Count -ne $Seeds.Count) { throw 'Specify one or more distinct seeds' }
    $configs = if ($Configuration -eq 'Both') { @('Baseline','Modular') } else { @($Configuration) }
    $results = @{}
    $cases = @($Seeds | ForEach-Object { @{name="seed-$_"; seed=$_; plusarg="""SEED=$_"""; negative=$false} })
    $cases += @{name='negative-control'; seed=1; plusarg='NEG_CTRL'; negative=$true}
    foreach ($config in $configs) {
        $directory = Join-Path $run $config.ToLowerInvariant()
        New-Item -ItemType Directory $directory | Out-Null
        $sources = @(Join-Path $root 'design.sv')
        if ($config -eq 'Modular') {
            $manifest = Invoke-Tool $directory 'rtl-manifest' vivado "-mode batch -source ""$PSScriptRoot\export_rtl_sources.tcl"""
            $sources = @([regex]::Matches($manifest, '(?m)^RTL_SOURCE=([^\r\n]+)') |
                ForEach-Object { $_.Groups[1].Value })
            if ($sources.Count -ne 11) { throw 'Manifest did not resolve eleven extracted sources' }
        }
        $quoted = ($sources | ForEach-Object { """$_""" }) -join ' '
        $null = Invoke-Tool $directory 'rtl-compile' xvlog "--sv $quoted"
        $null = Invoke-Tool $directory 'rtl-elaborate' xelab 'work.bridge_top -s bridge_rtl'
        $null = Invoke-Tool $directory 'tb-compile' xvlog "--sv -i ""$root"" ""$root\testbench.sv"""
        $null = Invoke-Tool $directory 'tb-elaborate' xelab 'work.tb_top -s bridge_tb'
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'run_simulation.tcl') -Destination $directory
        $results[$config] = [ordered]@{}
        foreach ($case in $cases) {
            $log = Invoke-Tool $directory $case.name xsim "bridge_tb -onerror quit -tclbatch run_simulation.tcl -testplusarg $($case.plusarg)"
            try {
                $result = Read-XsimVerdict $log $case.seed -NegativeControl:$case.negative
            } catch {
                throw "$config/$($case.name): $_"
            }
            $results[$config][$case.name] = $result
            Write-Output "$config/$($case.name) PASS"
        }
        $results[$config] | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $directory 'results.json')
    }
    if ($Configuration -eq 'Both') {
        foreach ($case in $cases) {
            $name = $case.name
            if (($results.Baseline[$name] | ConvertTo-Json -Depth 10 -Compress) -cne
                ($results.Modular[$name] | ConvertTo-Json -Depth 10 -Compress)) {
                throw "Baseline and modular functional records differ for $name"
            }
        }
    }
    @{status='PASS'; configuration=$Configuration; run=$run; scenarios=$cases.name} |
        ConvertTo-Json -Compress | Tee-Object -FilePath (Join-Path $run 'verdict.json')
    exit 0
} catch {
    @{status='FAIL'; configuration=$Configuration; run=$run; reason=$_.Exception.Message} |
        ConvertTo-Json -Compress | Tee-Object -FilePath (Join-Path $run 'verdict.json')
    exit 1
}
