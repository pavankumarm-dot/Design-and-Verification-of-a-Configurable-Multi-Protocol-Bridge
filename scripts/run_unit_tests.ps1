param(
    [string[]]$Tests = @('uart_tx','uart_rx','spi_master','spi_slave','i2c_master','i2c_slave','fifo','config_register','config_lock'),
    [ValidateRange(1,1800)][int]$TimeoutSeconds = 180,
    [string]$VivadoBin = $env:BRIDGE_VIVADO_BIN,
    [ValidateSet('stage2','stage5','stage6br','stage8')][string]$BuildStage='stage2',
    [switch]$InjectFailure
)
$ErrorActionPreference = 'Stop'
if (!$VivadoBin) { $VivadoBin='P:\AMDDesignTools\2026.1\Vivado\bin' }
$root=Split-Path $PSScriptRoot -Parent
$run=Join-Path $root "build/$BuildStage/unit-$([guid]::NewGuid().ToString('N'))"
New-Item -ItemType Directory -Force $run | Out-Null
. (Join-Path $PSScriptRoot 'invoke_vivado_tool.ps1')
$all=[ordered]@{}
try {
    $VivadoBin=(Resolve-Path -LiteralPath $VivadoBin).Path
    $manifest=Invoke-Tool $run 'rtl-manifest' vivado "-mode batch -source ""$PSScriptRoot\export_rtl_sources.tcl"""
    $sources=@([regex]::Matches($manifest,'(?m)^RTL_SOURCE=([^\r\n]+)') | ForEach-Object {$_.Groups[1].Value})
    if($sources.Count -ne 12){throw 'Invalid RTL manifest'}
    $rtl=($sources | ForEach-Object {"""$_"""}) -join ' '
    foreach($test in $Tests){
        if($test -notin @('uart_tx','uart_rx','spi_master','spi_slave','i2c_master','i2c_slave','fifo','config_register','config_lock')){throw "Unknown test $test"}
        if($all.Contains($test)){throw "Repeated test $test"}
        $top="tb_$test"
        $group=if($test -eq 'config_lock'){'integration'}else{'unit'}
        $dir=Join-Path $run $test
        New-Item -ItemType Directory $dir | Out-Null
        try{
            $null=Invoke-Tool $dir compile xvlog "--sv -i ""$root\verification\vivado\unit"" $rtl ""$root\verification\vivado\$group\$top.sv"""
            $null=Invoke-Tool $dir elaborate xelab "work.$top -s unit"
            Copy-Item (Join-Path $PSScriptRoot 'run_simulation.tcl') $dir
            $plusarg=if($InjectFailure){'-testplusarg INJECT_FAILURE'}else{''}
            $log=Invoke-Tool $dir simulate xsim "unit -onerror quit -tclbatch run_simulation.tcl $plusarg"
            $markers=[regex]::Matches($log,'(?m)^UNIT_RESULT [^\r\n]+')
            if($markers.Count -ne 1){throw 'Expected exactly one unit result'}
            $result=[regex]::Match($markers[0].Value,"^UNIT_RESULT $top checks=(\d+) failures=(\d+)$")
            if(!$result.Success -or !$result.Groups[1].Value -or [int]$result.Groups[1].Value -lt 1 -or
               $result.Groups[2].Value -ne '0' -or $log -notmatch '(?m)^\$finish called at time' -or
               $log -match '(?m)^(UNIT_FAIL|LOCK_FAIL)'){
                throw "Unexpected verdict: $($markers[0].Value)"
            }
            $all[$test]=@{status='PASS';checks=[int]$result.Groups[1].Value}
        }catch{
            $all[$test]=@{status='FAIL';reason=$_.Exception.Message}
        }
    }
    if (!$all.Count -or @($all.Values | Where-Object status -eq FAIL).Count){throw 'One or more unit tests failed'}
    $status='PASS'; $code=0; $reason=''
}catch{
    $status='FAIL'; $code=1; $reason=$_.Exception.Message
}
@{status=$status;run=$run;tests=$all;reason=$reason} | ConvertTo-Json -Depth 6 -Compress |
    Tee-Object -FilePath (Join-Path $run 'verdict.json')
exit $code
