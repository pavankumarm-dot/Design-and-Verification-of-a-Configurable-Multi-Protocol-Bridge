param(
    [ValidateSet('all','smoke','exhaustive','matrix','burst','fifo','modes','arbitration','errors','reset','maximum','random','performance')]
    [string[]]$Tests=@('smoke'),
    [uint32[]]$Seeds=@(1,7,42,123,2026),
    [ValidateRange(1,1800)][int]$TimeoutSeconds=240,
    [string]$VivadoBin=$env:BRIDGE_VIVADO_BIN,
    [switch]$Waves,
    [ValidateSet('stage3','stage5','stage6br','stage7','stage8')][string]$BuildStage='stage3',
    [switch]$InjectFailure
)
$ErrorActionPreference='Stop'
if(!$VivadoBin){$VivadoBin='P:\AMDDesignTools\2026.1\Vivado\bin'}
. (Join-Path $PSScriptRoot 'invoke_vivado_tool.ps1')
. (Join-Path $PSScriptRoot 'check_integration_log.ps1')
$root=Split-Path $PSScriptRoot -Parent
$run=Join-Path $root "build/$BuildStage/run-$([guid]::NewGuid().ToString('N'))"
New-Item -ItemType Directory -Force $run | Out-Null
if($Tests -contains 'all'){$Tests=@('smoke','exhaustive','matrix','burst','fifo','modes','arbitration','errors','reset','maximum','random','performance')}
$results=[ordered]@{}
$failure=$null
try {
    $VivadoBin=(Resolve-Path -LiteralPath $VivadoBin).Path
    $manifest=Invoke-Tool $run 'manifest' vivado "-mode batch -source ""$PSScriptRoot\export_rtl_sources.tcl"""
    $rtl=@([regex]::Matches($manifest,'(?m)^RTL_SOURCE=([^\r\n]+)')|ForEach-Object {$_.Groups[1].Value})
    if($rtl.Count -ne 12){throw 'Incomplete modular RTL manifest'}
    $files=($rtl|ForEach-Object {"""$_"""}) -join ' '
    $tb=Join-Path $root 'verification/vivado/integration'
    $null=Invoke-Tool $run compile xvlog "--sv -i ""$tb\common"" $files ""$tb\tb_bridge_integrated.sv"""
    $null=Invoke-Tool $run elaborate xelab 'work.tb_bridge_integrated -debug typical -s integrated'
    Copy-Item (Join-Path $PSScriptRoot 'run_simulation.tcl') $run
    foreach($test in $Tests){
        $trialSeeds=if($test -eq 'random'){$Seeds}else{@([uint32]1)}
        foreach($seed in $trialSeeds){
            $name="$test-$seed"
            if($results.Contains($name)){throw "Duplicate scenario $name"}
            $options="-testplusarg ""CASE=$test"" -testplusarg ""SEED=$seed"""
            if($Waves -and $test -ne 'maximum'){
                $options+=' -testplusarg WAVES'
            }
            if($InjectFailure){$options+=' -testplusarg INJECT'}
            try {
                $log=Invoke-Tool $run $name xsim "integrated -onerror quit -tclbatch run_simulation.tcl -wdb $name.wdb $options"
                $results[$name]=Read-IntegrationVerdict $log $test $seed
            }catch{
                $results[$name]=@{status='FAIL';reason=$_.Exception.Message}
            }
            if($Waves -and (Test-Path (Join-Path $run 'bridge.vcd'))){
                Move-Item -LiteralPath (Join-Path $run 'bridge.vcd') -Destination (Join-Path $run "$name.vcd")
            }
            "$name $($results[$name].status)"
        }
    }
}catch{$failure=$_.Exception.Message}
$status=if($failure -or !$results.Count -or @($results.Values|Where-Object status -eq FAIL).Count){'FAIL'}else{'PASS'}
@{status=$status;run=$run;tests=$results;reason=$failure} | ConvertTo-Json -Depth 9 -Compress |
    Tee-Object -FilePath (Join-Path $run 'verdict.json')
if($status -eq 'FAIL'){exit 1}
