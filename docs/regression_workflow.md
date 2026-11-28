# Windows XSim regression workflow

From the repository root in PowerShell, run:

    .\scripts\run_xsim.cmd
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts\test_xsim_log_checker.ps1
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts\check_source_equivalence.ps1

Default execution runs baseline and modular RTL with seeds 1 and 7 and one NEG_CTRL scenario per configuration. The negative run uses the testbench's default seed 1. For a seed array, invoke the PowerShell script directly from a PowerShell session:

    & .\scripts\run_regression.ps1 -Configuration Modular -Seeds 1,7 -TimeoutSeconds 120

The Vivado bin path defaults to P:\AMDDesignTools\2026.1\Vivado\bin. Override it with BRIDGE_VIVADO_BIN or -VivadoBin. A unique run directory under build/stage1 holds independent baseline and modular build directories. The 120-second default applies to each tool invocation, which is terminated as a process tree upon timeout. HDL also retains its original watchdog. Quote SEED plusargs through CMD to prevent equals signs from being split.

Each run directory contains verdict.json and retains tool and scenario logs. A completed configuration has results.json with parsed counts and scoreboard records. Terminal JSON status and script exit code are authoritative for automation. The parser requires the requested seed, terminal PASS followed by normal testbench finish, exactly 133 ordered passing scoreboard IDs, each of the six modes, 25 additional expectations and 58 directed checks. The summary's generated field includes the additional expectations, so it derives the generator count as 133 minus 25 and checks the driver's separate count of 108. All six covergroup reports, all twelve production assertions and the engine self-test are checked. The negative run expects 134 diagnostic events at the original negative assertion site and 134 matching sink starts. The parser is intentionally specific to the preserved baseline testbench and XSim diagnostics. Custom seeds must meet the same coverage contract.

For a temporary project creation check and separate SPI probe, use a fresh working directory for tool logs:

    New-Item -ItemType Directory -Force build/stage1/manual | Out-Null
    Set-Location build/stage1/manual
    & 'P:\AMDDesignTools\2026.1\Vivado\bin\vivado.bat' -mode batch -source ../../../scripts/create_project.tcl -tclargs xc7a35tcpg236-1
    & 'P:\AMDDesignTools\2026.1\Vivado\bin\vivado.bat' -mode batch -source ../../../scripts/probe_spi_reset.tcl -tclargs xc7a35tcpg236-1

Project creation requires an explicit installed part. It uses a fresh directory under build/stage1/projects/ for each creation. The representative part is a diagnostic argument, and the workflow assigns no pins or clock constraints.

XSim receives a local copy of run_simulation.tcl. An initial diagnostic run showed that XSim interpreted backslashes in an absolute Tcl filename as escapes and fell into its prompt. The wall-clock limit caught that attempt. The current launcher uses the local filename and selects quit on simulator errors.


For project-creation automation, check for PROJECT_PATH and the requested PROJECT_PART in the log. The invalid-part test printed ERROR before creating a project, although the Vivado batch launcher returned 0 after the Tcl exit 2.

For Stage 2 use run_xsim.cmd -Configuration Modular. The negative control expects one deliberate diagnostic per reported sink start and continues to enforce zero production failures. The Stage 1 equivalence command applies to commit f0a048c. Use scripts/check_original_sources.ps1 for source protection on Stage 2. See [unit workflow](stage2_unit_verification.md).

Stage 3 uses .\scripts\run_integration_tests.cmd -Tests all. Select a subset or seed array directly from PowerShell, for example & .\scripts\run_integration_tests.ps1 -Tests random -Seeds 42. Use -Tests maximum for long completion tests and -Waves for representative short captures. Logs, waveform artifacts and verdict.json are isolated under build/stage3. See [Stage 3 verification](stage3_integrated_verification.md).

Stage 4 commands from PowerShell:

    .\scripts\run_full_verification.cmd -Suite smoke
    & .\scripts\run_full_verification.ps1 -Suite integrated,legacy,controls,rulecontrols,fixed,closure -Coverage
    & .\scripts\run_full_verification.ps1 -Suite integrated,legacy,unit -Checker Original -Coverage
    .\scripts\run_full_verification.cmd -Suite closure -Coverage -ReportCoverage
    .\scripts\test_assertion_log_checker.ps1

Select a seed array with -Seeds and a tool wall-clock limit with -TimeoutSeconds. Runs use fresh build/stage4 directories and local simulation Tcl. -ReportCoverage additionally requires a usable report and fails on the installed BASIC license even when instrumentation and functional checks pass.

Stage 4B licensed report recovery and targeted reruns are documented in the [structural coverage reporting workflow](structural_coverage_reporting_workflow.md).

## Stage 4C structural diagnostics

See the [unified coverage reporting workflow](unified_coverage_reporting_workflow.md) to reproduce the licensed XCRG probes and the single-hierarchy diagnostic simulation.

## Stage 5 synthesis and functional netlist regression

See the [Stage 5 workflow](synthesis_workflow.md) for the functional-bin gate, default synthesis and paired RTL/netlist checks.

## Stage 6 routed functional verification

See the [implementation workflow](implementation_workflow.md) for checkpoint validation, physical implementation, three-way functional comparison and the isolated timing probe.

Run scripts/run_stage6br.cmd regression for the corrected modular revision. The resulting evidence and synthesis gate are under reports/stage6br. [Reset workflow](reset_hardening_workflow.md)

## Stage 7 timing and performance regression

Run `scripts/run_stage7.cmd regression` to repeat the corrected 100 MHz RTL, synthesized and routed pin comparisons. Stage 7 also has isolated protocol performance, higher-frequency functional, timing-netlist and negative-control entry points. [Stage 7 workflow](stage7_characterization_workflow.md)

## Stage 8 virtual release verification

The Stage 8 runner separates the frozen RTL regression, fresh 100 MHz reference implementation, pin comparisons, SDF probes and release report. Start with the Windows CMD commands in the repository README. [Reproduction commands](../README.md#reproduce-from-windows-cmd) · [Final sign-off](final_engineering_signoff.md)
