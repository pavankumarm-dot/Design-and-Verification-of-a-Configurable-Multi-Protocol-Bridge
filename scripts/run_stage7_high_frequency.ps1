param([Parameter(Mandatory)][double]$Frequency)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/invoke_vivado_tool.ps1"
$VivadoBin='P:/AMDDesignTools/2026.1/Vivado/bin'
$TimeoutSeconds=300
$base="$root/verification/vivado"
$value=$Frequency.ToString([Globalization.CultureInfo]::InvariantCulture)
$impl="$root/build/stage7/implement-$value"
if ($Frequency -eq 100) {
    $row=Import-Csv "$root/reports/stage6br/artifact_manifest.csv" | Where-Object RelativePath -Match '/bridge_top_routed\.dcp$'
    $impl=Split-Path (Join-Path $root $row.RelativePath)
    $period=10.0
} else {
    $period=[double](Get-Content "$impl/clock_period.txt")
}
$cycle=[int][Math]::Round($period*1000)
$run=(New-Item -ItemType Directory "$root/build/stage7/high-$value-$([guid]::NewGuid().ToString('N'))").FullName
$env:TEMP=$run
$env:TMP=$run
$env:XILINX_LOCAL_USER_DATA='NO'
$bench=Get-Content "$base/integration/tb_bridge_integrated.sv" -Raw
$bench.Replace('1ns/1ps','1ps/1ps').Replace('    always #5 clk=~clk;', "    localparam int CYCLE_PS=$cycle; always #(clk ? CYCLE_PS-CYCLE_PS/2 : CYCLE_PS/2) clk=~clk;").Replace('#400000000','#2000000000') |
    Set-Content "$run/tb_bridge_integrated.sv" -Encoding ASCII
$source=Get-Content "$base/integration/common/bridge_scenarios.svh" -Raw
$declaration='    task automatic run_integrated_scenario;'
$source.Replace($declaration,('    '+[char]96+'include "stage7_high_frequency.svh"'+[Environment]::NewLine+$declaration)).Replace('            "performance":performance();','            "high":stage7_high_frequency();').Replace('#200;','#200000;') |
    Set-Content "$run/bridge_scenarios.svh" -Encoding ASCII
$models=Get-Content "$base/integration/common/bridge_models.svh" -Raw
$models.Replace('10*bdiv','CYCLE_PS*bdiv').Replace('9*bdiv','(9*CYCLE_PS/10)*bdiv').Replace('#(phase)','#(1000*phase)').Replace('spi_frame(data,8,period)','spi_frame(data,8,1000*period)').Replace('i2c_frame(data,address,period,0,a,d)','i2c_frame(data,address,1000*period,0,a,d)').Replace('#10;','#(CYCLE_PS);').Replace('#40;','#(4*CYCLE_PS);') |
    Set-Content "$run/bridge_models.svh" -Encoding ASCII
$monitors=Get-Content "$base/integration/common/bridge_monitors.svh" -Raw
$monitors.Replace('10*bdiv','CYCLE_PS*bdiv').Replace('(spi_edges==0?20:10)*sdiv','(spi_edges==0?2:1)*CYCLE_PS*sdiv').Replace('10*sdiv','CYCLE_PS*sdiv').Replace('40*idiv','4*CYCLE_PS*idiv').Replace('*idiv*10','*idiv*CYCLE_PS') |
    Set-Content "$run/bridge_monitors.svh" -Encoding ASCII
foreach ($design in 'rtl','synthesized','routed') {
    $dir=(New-Item -ItemType Directory "$run/$design").FullName
    if ($design -eq 'rtl') {
        $manifest=Invoke-Tool $dir manifest vivado "-mode batch -source ""$PSScriptRoot/export_rtl_sources.tcl"""
        $files=@([regex]::Matches($manifest,'(?m)^RTL_SOURCE=([^\r\n]+)') | ForEach-Object {$_.Groups[1].Value})
        if ($files.Count -ne 12) {throw 'Incomplete RTL manifest'}
        $sources=($files | ForEach-Object {'"{0}"' -f $_}) -join ' '
        $null=Invoke-Tool $dir design xvlog "--sv $sources"
        $units='work.tb_bridge_integrated'
    } else {
        $netlist=if ($design -eq 'routed') {"$impl/bridge_top_funcsim.v"} else {"$impl/synthesized/bridge_top_funcsim.v"}
        $null=Invoke-Tool $dir design xvlog """$netlist"" ""$VivadoBin/../data/verilog/src/glbl.v"""
        $units='work.tb_bridge_integrated work.glbl -L unisims_ver -L unimacro_ver -L secureip'
    }
    $null=Invoke-Tool $dir bench xvlog "--sv -d STAGE5_PIN_ONLY -i ""$run"" -i ""$base/integration/common"" -i ""$base/post_synthesis"" -i ""$base/performance"" ""$run/tb_bridge_integrated.sv"""
    $null=Invoke-Tool $dir elaborate xelab "$units -s stage7_high"
    $log=Invoke-Tool $dir high xsim 'stage7_high -onerror quit -runall -testplusarg "CASE=high" -testplusarg "SEED=1"'
    if ($log -notmatch "(?m)^HIGH_COMPLETE,$cycle,114\r?$" -or
        $log -notmatch 'INTEGRATION_RESULT high seed=1 checks=\d+ failures=0 delivered=114') {
        throw "Higher-frequency test failed. See $dir/high.log"
    }
}
python -B "$PSScriptRoot/report_stage7.py" --compare-high $run
if ($LASTEXITCODE) {throw "Higher-frequency pin comparison failed in $run"}
$run
