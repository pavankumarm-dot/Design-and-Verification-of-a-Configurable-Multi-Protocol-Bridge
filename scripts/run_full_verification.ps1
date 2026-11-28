param(
    [ValidateSet('smoke','burst','integrated','maximum','legacy','unit','config_lock','controls','rulecontrols','fixed','closure','flush_handoff')]
    [string[]]$Suite=@('smoke'),
    [ValidateSet('Enhanced','Original')][string]$Checker='Enhanced',
    [switch]$Coverage,
    [switch]$ReportCoverage,
    [uint32[]]$Seeds=@(1,7,42,123,2026),
    [ValidateRange(1,1800)][int]$TimeoutSeconds=240,
    [string]$VivadoBin=$env:BRIDGE_VIVADO_BIN,
    [ValidateSet('stage4','stage4b','stage5','stage6br','stage8')][string]$BuildStage='stage4'
)
$ErrorActionPreference='Stop'
if(!$VivadoBin){$VivadoBin='P:\AMDDesignTools\2026.1\Vivado\bin'}
foreach($helper in 'invoke_vivado_tool','check_xsim_log','check_integration_log','check_assertion_log'){
    . (Join-Path $PSScriptRoot "$helper.ps1")
}
$root=Split-Path $PSScriptRoot -Parent
$run=Join-Path $root "build/$BuildStage/run-$([guid]::NewGuid().ToString('N'))"
New-Item -ItemType Directory -Force $run | Out-Null
$tb=Join-Path $root 'verification/vivado'
$a=Join-Path $tb 'assertions'
$checkers=" ""$a\bridge_completion_checker.sv"" ""$a\bridge_invariant_checker.sv"" ""$a\bridge_assertions_vivado.sv"""
$records=[ordered]@{}
$artifactErrors=@()
$failure=$null
try{
    $VivadoBin=(Resolve-Path -LiteralPath $VivadoBin).Path
    $manifest=Invoke-Tool $run manifest vivado "-mode batch -source ""$PSScriptRoot\export_rtl_sources.tcl"""
    $sourceList=@([regex]::Matches($manifest,'(?m)^RTL_SOURCE=([^\r\n]+)')|ForEach-Object {$_.Groups[1].Value})
    if($sourceList.Count -ne 12){throw 'Invalid modular manifest'}
    $rtl=($sourceList|ForEach-Object {"""$_"""}) -join ' '
    $selections=@(
        foreach($item in $Suite){
            if($item -eq 'unit'){
                'uart_tx','uart_rx','spi_master','spi_slave','i2c_master','i2c_slave','fifo','config_register','config_lock'
            }else{$item}
        }
    )
    foreach($selected in $selections){
        $dir=Join-Path $run $selected
        New-Item -ItemType Directory $dir | Out-Null
        $family=$selected
        $verifyRules=$false
        $sources=$rtl
        $include=''
        $caseList=@()
        $cc=if($Coverage){' -cc_type sbct'}else{''}
        switch($selected){
            {$_ -in @('integrated','smoke','burst','maximum','fixed')}{
                $top='tb_bridge_integrated';$family='integration'
                $include="-i ""$tb\integration\common"""
                $sources+=" ""$tb\integration\$top.sv"""
                if($Checker -eq 'Enhanced'){
                    $sources+=$checkers;$verifyRules=$true
                }
                if($selected -eq 'fixed'){
                    $sources+=" ""$root\assertions.sv"" ""$a\legacy_deadline_probe.sv"""
                    $local=Join-Path $dir 'common'
                    New-Item -ItemType Directory $local | Out-Null
                    Copy-Item "$tb/integration/common/*.svh" $local
                    $scenarioPath=Join-Path $local 'bridge_scenarios.svh'
                    $scenarioText=[IO.File]::ReadAllText($scenarioPath)
                    $anchor='(?ms)(task automatic maximum;\s*int bound;\s*for\(int m=0;m<)6(;m\+\+\))'
                    if([regex]::Matches($scenarioText,$anchor).Count -ne 1){throw 'Fixed-probe generation anchor changed'}
                    [IO.File]::WriteAllText($scenarioPath,([regex]::Replace($scenarioText,$anchor,'${1}1$2')))
                    $include="-i ""$local"""
                }
                $matrix=if($selected -eq 'integrated'){
                    'smoke','exhaustive','matrix','burst','fifo','modes','arbitration','errors','reset','maximum','random','performance'
                }elseif($selected -in @('smoke','burst')){$selected}else{'maximum'}
                $caseList=@(foreach($test in $matrix){
                    $use=if($test -eq 'random'){$Seeds}else{@(1)}
                    foreach($seed in $use){
                        @{name="$test-$seed";case=$test;seed=$seed;opts="-testplusarg ""CASE=$test"" -testplusarg ""SEED=$seed"""}
                    }
                })
            }
            'legacy'{
                $top='tb_top'
                $include="-i ""$root"""
                $sources+=" ""$root\testbench.sv"""
                if($Checker -eq 'Enhanced'){$sources+=$checkers;$verifyRules=$true}
                $caseList=@(foreach($seed in 1,7){@{name="seed-$seed";seed=$seed;opts="-testplusarg ""SEED=$seed"""}})
                $caseList+=@{name='negative-control';seed=1;negative=$true;opts='-testplusarg NEG_CTRL'}
            }
            'controls'{
                $top='tb_completion_checker';$cc=''
                $sources="""$a\bridge_completion_checker.sv"" ""$a\$top.sv"""
                $expected=[ordered]@{positive='';late='D_LATE';missing='D_MISSING';duplicate='D_UNEXPECTED';wrong='D_DESTINATION';overlap='D_START'}
                $caseList=@(foreach($name in $expected.Keys){
                    @{name=$name;expected=$expected[$name];opts="-testplusarg ""TRIAL=$name"""}
                })
            }
            'rulecontrols'{
                $top='tb_invariant_checker';$cc=''
                $sources="""$a\bridge_invariant_checker.sv"" ""$a\$top.sv"""
                $expected=[ordered]@{positive='';multiple='R_ROUTE';route='R_ROUTE';range='R_FIFO_RANGE';flags='R_FIFO_FLAGS';occupancy='R_FIFO_UPDATE';mutation='R_CONFIG_STABLE';sticky='R_STICKY';uart='R_UART_RX';spi='R_SPI_ALIGN';i2c='R_I2C_NACK';unknown='R_KNOWN'}
                $caseList=@(foreach($name in $expected.Keys){
                    @{name=$name;expected=$expected[$name];opts="-testplusarg ""TRIAL=$name"""}
                })
            }
            'closure'{
                $top='tb_stage4_closure'
                $include="-i ""$tb\unit"""
                $sources+=" ""$a\$top.sv"""
                $caseList=@(@{name='closure';opts=''})
            }
            default{
                $top="tb_$selected";$family='unit'
                $folder=switch($selected){'config_lock'{'integration'} 'flush_handoff'{'coverage'} default{'unit'}}
                $include="-i ""$tb\unit"""
                $unitSource=Join-Path $tb "$folder/$top.sv"
                if($selected -eq 'config_lock' -and $Checker -eq 'Enhanced'){
                    $unitText=[IO.File]::ReadAllText($unitSource)
                    $anchor='        $display("UNIT_RESULT tb_config_lock'
                    if(!$unitText.Contains($anchor)){throw 'Config-lock unit verdict anchor changed'}
                    $drain="        wait (!dut.busy && dut.fifo_empty);"+[Environment]::NewLine+
                           "        repeat(3) @(negedge clk);"+[Environment]::NewLine
                    $unitSource=Join-Path $dir "$top.sv"
                    [IO.File]::WriteAllText($unitSource,$unitText.Replace($anchor,$drain+$anchor))
                    $sources+=$checkers;$verifyRules=$true
                }
                $sources+=" ""$unitSource"""
                $caseList=@(@{name=$selected;opts=''})
            }
        }
        $null=Invoke-Tool $dir compile xvlog "--sv $include $sources"
        $debug=if($family -eq 'integration'){' -debug typical'}else{''}
        if(!$cc){$null=Invoke-Tool $dir elaborate xelab "work.$top -s stage4$debug"}
        Copy-Item (Join-Path $PSScriptRoot 'run_simulation.tcl') $dir
        foreach($case in $caseList){
            $name=$case.name
            try{
                $opts=$case.opts
                if($selected -in @('maximum','fixed') -or $case.case -in @('maximum','matrix','errors')){$opts+=' -testplusarg DEADLINE_TRACE'}
                $snapshot='stage4'
                $db=$null
                if($cc){
                    $snapshot='cov_'+($name -replace '-','_')
                    $null=Invoke-Tool $dir "elaborate-$name" xelab "work.$top -s $snapshot$cc$debug"
                    $db=Join-Path $dir "xsim.codeCov/$snapshot/xsim.CCInfo"
                }
                $log=Invoke-Tool $dir $name xsim "$snapshot -onerror quit -tclbatch run_simulation.tcl $opts"
                if($cc){Assert-Stage4CoverageArtifact $db Database}
                if($selected -eq 'fixed'){
                    if($log -notmatch '(?m)^INTEGRATION_RESULT maximum seed=1 checks=\d+ failures=0 delivered=1\r?$' -or
                       $log -notmatch '(?m)^TRANSACTION,maximum,1,1,0,a0,a0,0,0,' -or
                       $log -notmatch '(?m)^LEGACY_FIXED_FAILURES=1\r?$'){
                        throw 'Fixed-probe pin verdict or legacy failure count was wrong'
                    }
                    $legacyFailures=@([regex]::Matches($log,'(?m)^Time: .* Scope: .*legacy_deadline_probe File: .*assertions\.sv Line:(\d+)\r?$'))
                    if($legacyFailures.Count -ne 1 -or $legacyFailures[0].Groups[1].Value -ne '101'){
                        throw 'Fixed-probe legacy failure did not isolate A6'
                    }
                    $functional=@{delivered=1;legacyFailures=1}
                }elseif($family -eq 'integration'){
                    $functional=Read-IntegrationVerdict $log $case.case $case.seed
                }elseif($family -eq 'legacy'){
                    $functional=Read-XsimVerdict $log $case.seed -NegativeControl:([bool]$case.negative)
                }elseif($family -in @('controls','rulecontrols')){
                    if($log -notmatch "(?m)^CONTROL_END $name\r?$"){throw 'Missing control terminal marker'}
                    $functional=$null
                }else{
                    $marker=[regex]::Match($log,"(?m)^UNIT_RESULT $top checks=(\d+) failures=0\r?$")
                    if(!$marker.Success -or [int]$marker.Groups[1].Value -lt 1 -or $log -notmatch '(?m)^\$finish called at time'){
                        throw 'Bad unit verdict'
                    }
                    $functional=@{checks=[int]$marker.Groups[1].Value}
                }

                $assertion=$null
                if($verifyRules -or $family -eq 'controls'){$assertion=Read-AssertionLog $log $case.expected -Rules:$verifyRules}
                if($family -eq 'rulecontrols'){$assertion=Read-RuleControlLog $log $case.expected}
                $records["$selected/$name"]=@{status='PASS';functional=$functional;assertion=$assertion;coverageDb=$db}
            }catch{
                $records["$selected/$name"]=@{status='FAIL';reason=$_.Exception.Message}
            }
            "$selected/$name $($records["$selected/$name"].status)"
        }
        if($cc -and $ReportCoverage){
            try{
                $null=Invoke-Tool $dir report xcrg '-cov_db_dir . -report_dir coverage-report -report_format text'
                Assert-Stage4CoverageArtifact "$dir/coverage-report" Report
            }catch{$artifactErrors+=@("$selected : $($_.Exception.Message)")}
        }
    }
}catch{$failure=$_.Exception.Message}
$status=if($failure -or !$records.Count -or $artifactErrors.Count -or @($records.Values|Where-Object status -ne PASS).Count){'FAIL'}else{'PASS'}
$result=@{status=$status;run=$run;checker=$Checker;coverageRequested=[bool]$Coverage;reportErrors=$artifactErrors;tests=$records;reason=$failure}
$json=$result|ConvertTo-Json -Depth 12 -Compress
[IO.File]::WriteAllText((Join-Path $run 'verdict.json'),$json)
@{status=$status;run=$run;cases=$records.Count;reason=$failure;reportErrors=$artifactErrors}|ConvertTo-Json -Compress
if($status -ne 'PASS'){exit 1}
