param(
    [string]$Manifest = 'reports/stage4/coverage_database_manifest.csv',
    [string]$VivadoBin = 'P:\AMDDesignTools\2026.1\Vivado\bin',
    [ValidateRange(1,1800)][int]$TimeoutSeconds = 120,
    [switch]$Probe,
    [switch]$MergeGroups
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/invoke_vivado_tool.ps1"
Push-Location (Split-Path $PSScriptRoot -Parent)
try {
    $root = (Get-Location).Path
    $run = New-Item -ItemType Directory ("build/stage4b/recovery-" + [guid]::NewGuid().ToString('N'))
    $version = Invoke-Tool $run.FullName version xcrg '-help'
    if ($version -notmatch 'Vivado Simulator v2026\.1|Coverage Report Generator v2026\.1') { throw 'Unexpected XCRG version' }
    $rows = @(Import-Csv -LiteralPath $Manifest)
    if ($rows.Count -ne 29 -or @($rows.DatabasePath | Sort-Object -Unique).Count -ne 29) {
        throw 'Expected 29 distinct Stage 4 databases'
    }
    foreach ($row in $rows) {
        $file = Get-Item -LiteralPath $row.DatabasePath
        if ($file.Length -ne [long]$row.Bytes -or (Get-FileHash -LiteralPath $file.FullName).Hash -ne $row.SHA256 -or
            $file.Directory.Name -ne $row.Snapshot -or $row.VivadoVersion -notlike '2026.1*' -or
            $row.RequestedMetrics -ne 'statement, branch, condition, toggle') {
            throw "Database manifest mismatch: $($row.DatabasePath)"
        }
    }
    foreach ($line in Get-Content reports/stage4/source_integrity.txt) {
        if ($line -match '(rtl[/\\][\w.]+).*?([A-Fa-f0-9]{64})') {
            if ((Get-FileHash -LiteralPath $Matches[1]).Hash -ne $Matches[2]) {
                throw "RTL source mismatch: $($Matches[1])"
            }
        }
    }
    function New-CoverageReport($Id, $Inputs) {
        $out = New-Item -ItemType Directory (Join-Path $run.FullName $Id)
        $inputArgs = foreach ($row in $Inputs) {
            $directory = (Get-Item -LiteralPath $row.DatabasePath).Directory.Parent.Parent.FullName
            "-cov_db_dir `"$directory`" -cov_db_name `"$($row.Snapshot)`""
        }
        $arguments = ($inputArgs -join ' ') + ' -report_dir report -report_format all -merge_dir merge -merge_db_name recovered -log native.log'
        $result = Invoke-Tool $out.FullName console xcrg $arguments
        if ($result -notmatch 'Code Coverage Report Generation done' -or
            $result -match '(?im)license.*(?:reject|not available|required)|incompatible') {
            throw "XCRG diagnostics in $($out.FullName)"
        }
        foreach ($relative in 'report/codeCoverageReport/dashboard.txt','report/codeCoverageReport/dashboard.html','merge/xsim.codeCov/recovered/xsim.CCInfo') {
            if ((Get-Item -LiteralPath (Join-Path $out.FullName $relative)).Length -le 0) { throw "Empty artifact: $relative" }
        }
        [pscustomobject]@{Id=$Id;Scenario=$Inputs.Scenario -join ';';Seed=$Inputs.Seed -join ';';Inputs=@($Inputs).Count;
            Exit=0;Valid=$true;Path=$out.FullName.Substring($root.Length+1);Command="xcrg $arguments"}
    }
    $selected = if ($Probe) { $rows | Where-Object Scenario -eq closure/closure } else { $rows }
    $results = foreach ($row in $selected) { New-CoverageReport ($row.Scenario -replace '/','-') @($row) }
    if ($MergeGroups -and !$Probe) {
        $results += foreach ($group in ($rows | Group-Object Top | Where-Object Count -gt 1)) {
            New-CoverageReport "merge-$($group.Name)" $group.Group
        }
    }
    $results | Export-Csv (Join-Path $run.FullName 'index.csv') -NoTypeInformation
    $run.FullName
} finally {
    Pop-Location
}
