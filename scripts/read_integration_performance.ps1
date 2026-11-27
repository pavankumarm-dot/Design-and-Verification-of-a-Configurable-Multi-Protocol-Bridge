param([string]$LogDirectory)
$ErrorActionPreference='Stop'
if(!$LogDirectory){throw 'Provide the directory containing performance-1.log, maximum-1.log and fifo-1.log'}
$logRoot=(Resolve-Path -LiteralPath $LogDirectory).Path
$routes='UART to SPI','SPI to UART','UART to I2C','I2C to UART','SPI to I2C','I2C to SPI'
$engine='SPI','UART','I2C','UART','I2C','SPI'
function Decimal([double]$Value){[Math]::Round($Value,3).ToString([Globalization.CultureInfo]::InvariantCulture)}
$rows=@(
    foreach($kind in 'performance','maximum'){
        $log=Get-Content (Join-Path $logRoot "$kind-1.log")
        $sources=@{};$events=@{};$bounds=@{}
        foreach($line in $log){
            $p=$line.Split(',')
            switch($p[0]){
                SOURCE_TIMING {$sources[[int]$p[1]]=@([long]$p[2],[long]$p[3])}
                INTERNAL_TIMING {$events[[int]$p[1]]=@([long]$p[2],[long]$p[3],[long]$p[4],[long]$p[5])}
                MAXIMUM {$bounds[[int]$p[1]]=[long]$p[2]}
            }
        }
        foreach($line in $log | Where-Object {$_ -cmatch '^TRANSACTION,'}){
            $p=$line.Split(',')
            if($p.Count -ne 16){throw 'Incomplete transaction timing record'}
            $id=[int]$p[3];$mode=[int]$p[4]
            $source=$sources[$id];$event=$events[$id]
            if(!$source -or !$event){throw "Missing event for $kind/$id"}
            $pinEnd=[long]$p[11];$pinCycles=[long]$p[10]/10;$latency=[long]$p[9]/10
            $pinStart=$pinEnd-10*$pinCycles
            $baud=[int]$p[12];$spi=[int]$p[13];$i2c=[int]$p[14]
            $requestToPin=($pinStart-$event[2])/10
            $requestToEngine=($event[3]-$event[2])/10-2
            $complete=($event[3]-$source[0])/10
            $predictedPin=switch($engine[$mode]){'UART'{10*$baud};'SPI'{18*$spi};'I2C'{77*$i2c}}
            $predictedEngine=switch($engine[$mode]){'UART'{10*$baud};'SPI'{18*$spi+$requestToPin};'I2C'{80*$i2c}}
            if($predictedPin -ne $pinCycles -or $predictedEngine -ne $requestToEngine -or
               $pinEnd-10*$latency -ne $source[0]){throw "Timing disagreement for $kind/$id"}
            if($kind -eq 'maximum' -and $complete -gt $bounds[$mode]){throw "Maximum deadline exceeded in mode $mode"}
            $index=($id-1)%35
            $category=$(if($kind -eq 'maximum'){'maximum'}elseif($index -le 2){@('minimum','default','intermediate')[$index]}else{'lossless_burst'})
            [pscustomobject]@{
                Scenario=$kind;Mode=$mode;Route=$routes[$mode];Category=$category;Id=$id
                BaudDivider=$baud;SpiDivider=$spi;I2cDivider=$i2c
                SourceStartNs=$source[0];SourceEndNs=$source[1];SourceDurationCycles=($source[1]-$source[0])/10
                FifoAcceptNs=$event[0];AcceptedToFifoHandoffCycles=0;SourceEndToAcceptanceCycles=($event[0]-$source[1])/10
                FifoWaitingCycles=($event[1]-$event[0])/10;SchedulingCycles=($event[2]-$event[1])/10
                RequestToPinStartCycles=$requestToPin;DestinationStartNs=$pinStart;DestinationEndNs=$pinEnd
                PinDurationCycles=$pinCycles;AnalyticalPinCycles=$predictedPin
                RequestToEngineDoneCycles=$requestToEngine;AnalyticalEngineCycles=$predictedEngine
                EndToEndPinCycles=$latency;PinEndToCompletionObservedCycles=($event[3]-$pinEnd)/10
                RequestToCompletionObservedCycles=($event[3]-$event[2])/10
                EndToEndCompletionObservedCycles=$complete
                MaximumBoundCycles=$(if($kind -eq 'maximum'){$bounds[$mode]}else{$null})
            }
        }
    }
)
if($rows.Count -ne 216){throw "Expected 216 timing samples, got $($rows.Count)"}

$performance=Get-Content (Join-Path $logRoot 'performance-1.log')
$overload=Get-Content (Join-Path $logRoot 'fifo-1.log')
$groups=@(
    for($m=0;$m -lt 6;$m++){
        foreach($category in 'minimum','default','intermediate','maximum','lossless_burst','overload'){
            $samples=@($rows|Where-Object {$_.Mode -eq $m -and $_.Category -eq $category})
            $latency=$samples.EndToEndPinCycles|Measure-Object -Minimum -Maximum -Average
            $n=$samples.Count;$attempted=$n;$window=0;$steady=0;$occupancy=1
            if($category -eq 'lossless_burst'){
                $record=($performance|Where-Object {$_ -match "^THROUGHPUT,$m,"}).Split(',')
                if([int]$record[2] -ne 32 -or $n -ne 32){throw "Invalid burst data for mode $m"}
                $window=[long]$record[3]
                $steady=23e9/($samples[27].DestinationEndNs-$samples[4].DestinationEndNs)
                $edges=@(
                    foreach($sample in $samples){
                        [pscustomobject]@{time=$sample.FifoAcceptNs;delta=1}
                        [pscustomobject]@{time=$sample.FifoAcceptNs+10*$sample.FifoWaitingCycles;delta=-1}
                    }
                )
                $depth=0;$occupancy=0
                foreach($edge in $edges|Group-Object time|Sort-Object {[long]$_.Name}){
                    $depth+=($edge.Group.delta|Measure-Object -Sum).Sum
                    $occupancy=[Math]::Max($occupancy,$depth)
                }
            }elseif($category -eq 'overload'){
                $records=@($overload|Where-Object {$_ -match "^OVERLOAD,$m,"})
                if(!$records.Count){continue}
                $window=($records|ForEach-Object {[long]$_.Split(',')[6]}|Measure-Object -Sum).Sum
                $n=9*$records.Count;$attempted=12*$records.Count;$occupancy=8
            }
            $rate=$(if($window){$n*1e9/$window}else{0})
            [pscustomobject]@{
                Mode=$m;Route=$routes[$m];Category=$category;Samples=$n;Attempted=$attempted
                MinLatencyCycles=$latency.Minimum;MeanLatencyCycles=$(if($latency.Count){Decimal $latency.Average});MaxLatencyCycles=$latency.Maximum
                BurstWindowCycles=$(if($window){$window/10})
                PayloadBytesPerSecond=$(if($rate){Decimal $rate})
                PayloadBitsPerSecond=$(if($rate){Decimal (8*$rate)})
                DestinationTransactionsPerSecond=$(if($rate){Decimal $rate})
                SourceAttemptsPerSecond=$(if($window){Decimal ($attempted*1e9/$window)})
                SteadyPayloadBytesPerSecond=$(if($steady){Decimal $steady})
                SteadyPayloadBitsPerSecond=$(if($steady){Decimal (8*$steady)})
                MaximumFifoOccupancy=$occupancy
            }
        }
    }
)
[pscustomobject]@{Transactions=$rows;Summary=$groups}
