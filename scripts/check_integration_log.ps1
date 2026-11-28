function Read-IntegrationVerdict {
    param([string]$Log,[string]$Scenario,[uint32]$Seed)
    $pattern='(?m)^INTEGRATION_RESULT (?<case>[a-z]+) seed=(?<seed>\d+) checks=(?<checks>\d+) failures=(?<failures>\d+) delivered=(?<delivered>\d+)\r?$'
    $rows=[regex]::Matches($Log,$pattern)
    $finish=[regex]::Match($Log,'(?m)^\$finish called at time')
    if($rows.Count -ne 1 -or [regex]::Matches($Log,'(?m)^EXIT_CODE=0\r?$').Count -ne 1 -or !$finish.Success -or $rows[0].Index -ge $finish.Index -or
       $Log -match '(?m)^(?:INTEGRATION_FAIL|ERROR:|FATAL:|EXIT_CODE=(?!0\r?$))'){
        throw 'Missing clean terminal result or simulator completion'
    }
    $row=$rows[0].Groups
    if($row['case'].Value -cne $Scenario -or [uint32]$row['seed'].Value -ne $Seed -or
       [int]$row['checks'].Value -le 0 -or [int]$row['failures'].Value -ne 0){
        throw 'Scenario, seed or check result is inconsistent'
    }
    $names='attempted','validIngress','accepted','dropped','rejected','egress','delivered','nacked','flushed','aborted','unexpected','missing','capacityNack','ingressAborted','handoffAborted'
    $accounts=[regex]::Matches($Log,'(?m)^ACCOUNT,(\d+(?:,\d+){14})\r?$')
    if($accounts.Count -ne 1){throw 'Invalid accounting record'}
    $values=$accounts[0].Groups[1].Value.Split(',')
    $a=[ordered]@{}
    for($i=0;$i -lt $names.Count;$i++){$a[$names[$i]]=[int]$values[$i]}
    if($a.attempted -ne ($a.accepted+$a.dropped+$a.rejected+$a.capacityNack+$a.ingressAborted+$a.handoffAborted) -or $a.validIngress -ne ($a.accepted+$a.dropped+$a.capacityNack+$a.handoffAborted) -or
       $a.accepted -ne ($a.delivered+$a.nacked+$a.flushed+$a.aborted) -or $a.egress -ne ($a.delivered+$a.nacked) -or
       $a.unexpected -ne 0 -or $a.missing -ne 0 -or $a.delivered -ne [int]$row['delivered'].Value){
        throw 'Inconsistent transaction accounting'
    }
    $required=@{smoke=12;exhaustive=1536;matrix=48;burst=432;fifo=134;modes=73;arbitration=5;errors=5;reset=11;resetextended=20;maximum=6;random=200;performance=210}
    if(!$required.ContainsKey($Scenario) -or $a.delivered -ne $required[$Scenario]){
        throw "Unexpected delivery count for $Scenario ($($a.delivered))"
    }
    $modeRows=[regex]::Matches($Log,'(?m)^MODE_RESULT,([0-5]),(\d+),(\d+),(\d+),(\d+),(\d+),([a-fA-F0-9]{64})\r?$')
    if($modeRows.Count -ne 6){throw 'Expected six mode accounting rows'}
    $total=0
    for($i=0;$i -lt 6;$i++){
        $m=$modeRows[$i].Groups
        if([int]$m[1].Value -ne $i){throw 'Incorrect mode row order or duplicate'}
        $total += [int]$m[2].Value
        if($Scenario -eq 'exhaustive' -and ([int]$m[2].Value -ne 256 -or [int]$m[3].Value -ne 256 -or
            $m[7].Value -notmatch '^f{64}$')){throw "Incomplete exhaustive bitmap for mode $i"}
    }
    if($total -ne $a.delivered){throw 'Mode totals disagree with scoreboard'}
    [ordered]@{status='PASS';scenario=$Scenario;seed=$Seed;checks=[int]$row['checks'].Value;account=$a}
}
