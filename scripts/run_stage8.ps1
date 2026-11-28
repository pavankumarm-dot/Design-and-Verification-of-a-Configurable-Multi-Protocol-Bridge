param([ValidateSet('unit','integrated','regression','reference','pins','sdf','negative','waves','report','audit','demo')][string]$Action='demo')
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
Push-Location $root
try {
    $dir=(New-Item -ItemType Directory -Force 'build/stage8').FullName
    $null=New-Item -ItemType Directory -Force reports/stage8
    $env:TEMP=$dir
    $env:TMP=$dir
    $env:XILINX_LOCAL_USER_DATA='NO'
    switch ($Action) {
        unit { & scripts/run_unit_tests.ps1 -BuildStage stage8 }
        integrated { & scripts/run_integration_tests.ps1 -BuildStage stage8 -Tests all }
        regression { & scripts/run_stage8_regression.ps1 }
        reference { & scripts/run_stage8_implementation.ps1 }
        pins { & scripts/run_stage8_pins.ps1 }
        sdf { & scripts/run_stage8_sdf.ps1 }
        demo { & scripts/run_stage8_demo.ps1 }
        negative { & scripts/run_stage8_negative.ps1 }
        audit { python -B scripts/audit_stage8.py; if($LASTEXITCODE) {throw 'Historical integrity exceptions'} }
        report { python -B scripts/report_stage8.py; if($LASTEXITCODE) {throw 'Review Stage 8 sign-off'} }
        waves {
            $demo=(Get-Content build/stage8/demo.path).Trim()
            Push-Location $demo
            try { & P:/AMDDesignTools/2026.1/Vivado/bin/vivado.bat -mode gui -source "$root/verification/vivado/demo/open_waves.tcl" }
            finally {Pop-Location}
        }
    }
} finally {Pop-Location}
