$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
foreach($line in Get-Content (Join-Path $root 'reports/stage0/baseline_sha256.txt')){
    $expected,$name=$line -split '\s+',2
    $actual=(Get-FileHash -LiteralPath (Join-Path $root $name) -Algorithm SHA256).Hash
    if($actual -ne $expected){throw "Original source hash mismatch: $name"}
    "PASS $name $actual"
}
