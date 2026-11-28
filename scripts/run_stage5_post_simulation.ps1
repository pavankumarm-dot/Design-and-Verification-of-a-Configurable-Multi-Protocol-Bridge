param(
    [Parameter(Mandatory)][string]$SynthesisRun,
    [ValidateSet('RTL','Netlist')][string]$Design,
    [ValidateSet('smoke','exhaustive','matrix','burst','fifo','modes','arbitration','errors','reset','maximum','random')][string[]]$Cases=@('smoke'),
    [ValidateRange(1,1800)][int]$TimeoutSeconds=1800,
    [ValidateSet('stage5','stage6','stage6br','stage7','stage8')][string]$BuildStage='stage5',
    [switch]$InjectMismatch
)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/invoke_vivado_tool.ps1"
$root=Split-Path $PSScriptRoot -Parent
$VivadoBin='P:\AMDDesignTools\2026.1\Vivado\bin'
$synth=(Resolve-Path -LiteralPath $SynthesisRun).Path
$checkpoint=if($BuildStage -eq 'stage6' -or ($BuildStage -in 'stage6br','stage7','stage8' -and (Test-Path -LiteralPath "$synth/bridge_top_routed.dcp"))){'bridge_top_routed.dcp'}else{'bridge_top_synth.dcp'}
foreach($f in 'bridge_top_funcsim.v',$checkpoint){
    if((Get-Item -LiteralPath "$synth/$f").Length -eq 0){throw "Empty $f"}
}
& python -B "$PSScriptRoot/check_stage5_netlist_ports.py" $synth
if($LASTEXITCODE){throw 'Netlist interface validation failed'}
$run=New-Item -ItemType Directory "$root/build/$BuildStage/post-$Design-$([guid]::NewGuid().ToString('N'))" -Force
Write-Output $run.FullName
$env:TEMP=$run.FullName
$env:TMP=$run.FullName
$env:XILINX_LOCAL_USER_DATA='NO'
$tb="$root/verification/vivado"
$bench="--sv -d STAGE5_PIN_ONLY -i ""$tb/integration/common"" -i ""$tb/post_synthesis"" ""$tb/integration/tb_bridge_integrated.sv"""
$glbl='P:/AMDDesignTools/2026.1/Vivado/data/verilog/src/glbl.v'
if($Design -eq 'RTL'){
    $manifest=Invoke-Tool $run.FullName manifest vivado "-mode batch -source ""$PSScriptRoot/export_rtl_sources.tcl"""
    $files=@([regex]::Matches($manifest,'(?m)^RTL_SOURCE=([^\r\n]+)') | ForEach-Object {$_.Groups[1].Value})
    if($files.Count -ne 12){throw 'Expected twelve RTL sources'}
    $sources=($files|ForEach-Object {'"{0}"' -f $_}) -join ' '
    $null=Invoke-Tool $run.FullName design xvlog "--sv $sources"
    $elab='work.tb_bridge_integrated -s bridge_post'
}else{
    $null=Invoke-Tool $run.FullName design xvlog """$synth/bridge_top_funcsim.v"" ""$glbl"""
    $elab='work.tb_bridge_integrated work.glbl -L unisims_ver -L unimacro_ver -L secureip -s bridge_post'
}
$null=Invoke-Tool $run.FullName compile xvlog $bench
$result=Invoke-Tool $run.FullName elaborate xelab $elab
if($result -notmatch 'Built simulation snapshot bridge_post'){throw 'Missing snapshot'}
$rows=foreach($case in $Cases){
    $seeds=if($case -eq 'random'){1,7,42}else{1}
    foreach($seed in $seeds){
        $name="$case-$seed"
        $opts=if($InjectMismatch){' -testplusarg INJECT'}else{''}
        $null=Invoke-Tool $run.FullName $name xsim "bridge_post -onerror quit -runall -testplusarg ""CASE=$case"" -testplusarg ""SEED=$seed"" -wdb $name.wdb$opts"
        & python -B "$PSScriptRoot/check_stage5_post_log.py" "$run/$name.log" $case $seed
        if($LASTEXITCODE){throw "$Design $name failed validation"}
    }
}
$rows | Set-Content "$run/validated_cases.jsonl" -Encoding ASCII
