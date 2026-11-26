$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$original = [IO.File]::ReadAllText((Join-Path $root 'design.sv'))
$files = @(Get-ChildItem (Join-Path $root 'rtl') -File -Filter '*.sv')
$modules = [regex]::Matches($original, '(?ms)^module (\w+)\b.*?^endmodule[^\S\r\n]*(?:\r?\n|\z)')
if ($modules.Count -ne 11 -or $files.Count -ne 11) { throw 'Expected exactly eleven original and extracted modules' }
$assembled = [Text.StringBuilder]::new()
$offset = 0
foreach ($module in $modules) {
    $name = $module.Groups[1].Value
    $path = Join-Path $root "rtl/$name.sv"
    $file = [IO.File]::ReadAllText($path)
    $length = $module.Index + $module.Length - $offset
    # Git may apply different line endings after checkout.
    if ($file.Replace("`r`n", "`n") -cne $original.Substring($offset, $length).Replace("`r`n", "`n")) {
        throw "Extraction differs for $name"
    }
    $offset += $length
    $null = $assembled.Append($file)
    "PASS $name (module and preceding comments)"
}
if ($assembled.ToString().Replace("`r`n", "`n") -cne $original.Replace("`r`n", "`n")) {
    throw 'Concatenation differs from original design.sv'
}
'PASS full design reconstruction, with only CRLF/LF normalized'
foreach ($line in Get-Content (Join-Path $root 'reports/stage0/baseline_sha256.txt')) {
    $expected, $name = $line -split '\s+', 2
    $actual = (Get-FileHash (Join-Path $root $name) -Algorithm SHA256).Hash
    if ($actual -ne $expected) { throw "Original hash mismatch for $name" }
    "PASS original $name $actual"
}
