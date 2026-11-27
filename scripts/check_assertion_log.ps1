function Read-AssertionLog {
    param([string]$Log,[string]$ExpectedId='', [switch]$Rules)
    if($Log -notmatch '(?m)^\$finish called at time' -or
       $Log -notmatch '(?m)^EXIT_CODE=0\r?$' -or $Log -match '(?m)^(?:ERROR:|FATAL:|EXIT_CODE=TIMEOUT)'){
        throw 'Incomplete simulator completion'
    }
    $report=[regex]::Matches($Log,'(?m)^DEADLINE_REPORT enabled=(\d+) created=(\d+) completed=(\d+) cancelled=(\d+) expired=(\d+) outstanding=(\d+) failures=(\d+)\r?$')
    if($report.Count -ne 1){throw 'Missing or duplicate deadline report'}
    $enabled,$created,$completed,$cancelled,$expired,$pending,$errors=$report[0].Groups[1..7]|ForEach-Object {[long]$_.Value}
    if($enabled -le 0 -or $created -le 0 -or $pending -ne 0 -or $created -ne ($completed+$cancelled+$expired)){
        throw 'Outstanding or inconsistent obligations'
    }
    $ids=@([regex]::Matches($Log,'(?m)^ASSERT_FAIL ([A-Z0-9_]+)(?: |\r?$)')|ForEach-Object {$_.Groups[1].Value})
    if($ExpectedId){
        if($ids.Count -ne 1 -or $ids[0] -cne $ExpectedId -or $errors -ne 1){throw "Expected one $ExpectedId failure without unrelated failures"}
    }elseif($ids.Count -or $errors -or $expired){throw "Unexpected assertion failure: $($ids -join ',')"}
    $ruleRows=@([regex]::Matches($Log,'(?m)^RULE_REPORT,(R_[A-Z0-9_]+),(\d+),(\d+),(\d+)\r?$'))
    if($Rules){
        if($ruleRows.Count -ne 28 -or @($ruleRows|ForEach-Object {$_.Groups[1].Value}|Sort-Object -Unique).Count -ne 28){throw 'Missing rule activation records'}
        foreach($row in $ruleRows){
            if([long]$row.Groups[2].Value -le 0 -or [long]$row.Groups[4].Value -ne 0){throw "Rule failed: $($row.Value)"}
        }
    }
    [ordered]@{enabled=$enabled;created=$created;completed=$completed;cancelled=$cancelled;expired=$expired;outstanding=$pending;failures=$errors;expected=$ExpectedId}
}


function Read-RuleControlLog {
    param([string]$Log,[string]$ExpectedId='')
    if($Log -notmatch '(?m)^\$finish called at time' -or $Log -notmatch '(?m)^EXIT_CODE=0\r?$'){
        throw 'Incomplete rule-control run'
    }
    $rows=@([regex]::Matches($Log,'(?m)^RULE_REPORT,(R_[A-Z0-9_]+),(\d+),(\d+),(\d+)\r?$'))
    if($rows.Count -ne 25){throw 'Incomplete rule evidence'}
    $failures=@($rows|Where-Object {[int]$_.Groups[4].Value -ne 0})
    $markers=@([regex]::Matches($Log,'(?m)^ASSERT_FAIL (R_[A-Z0-9_]+) '))
    if($ExpectedId){
        if($failures.Count -ne 1 -or $markers.Count -ne 1 -or $failures[0].Groups[1].Value -cne $ExpectedId -or
            $markers[0].Groups[1].Value -cne $ExpectedId -or [int]$failures[0].Groups[4].Value -ne 1){
            throw "Failed isolation of $ExpectedId"
        }
    }elseif($failures.Count -or $markers.Count){throw 'Unexpected rule failure'}
    @{expected=$ExpectedId;actual=$failures.Count}
}

function Assert-Stage4CoverageArtifact {
    param([string]$Path,[ValidateSet('Database','Report')][string]$Kind)
    if($Kind -eq 'Database'){
        if(!(Test-Path -LiteralPath $Path -PathType Leaf) -or (Get-Item -LiteralPath $Path).Length -eq 0){
            throw "Missing or empty code coverage database: $Path"
        }
        return
    }
    if(!(Test-Path -LiteralPath $Path -PathType Container)){throw "Missing native report directory: $Path"}
    $files=@(Get-ChildItem -LiteralPath $Path -Recurse -File | Where-Object Length -gt 0)
    if(!$files.Count -or !($files | Select-String -Quiet -Pattern '(?i)(statement|branch|condition|toggle).*(?:\d|%)')){
        throw 'Coverage report is empty or has no recognizable metric counts'
    }
}
