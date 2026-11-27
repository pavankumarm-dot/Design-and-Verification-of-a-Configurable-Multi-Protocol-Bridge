# Unified coverage reporting workflow

Run from the repository root in Windows PowerShell with Vivado 2026.1 SW Build 6511674, the installed Enterprise reporting entitlement and Python 3.

```powershell
scripts/run_stage4c_coverage_probes.ps1
scripts/run_unified_coverage.cmd
```

Each invocation creates a fresh directory under `build/stage4c`. The exact per-tool commands and logs remain in that directory. Confirm the XCRG completion message and both native formats in the report directory.

```powershell
$smoke = (Import-Csv reports/stage4b/individual_database_results.csv |
    Where-Object Id -eq 'integrated-smoke-1').Path
python -B scripts/test_unified_coverage_checker.py "$smoke/report/codeCoverageReport"
python -B scripts/test_structural_coverage_checker.py reports/stage4b/individual_database_results.csv
```

The instance parser validates source and hierarchy, coverage counts and directional subtotals. The toggle reader expands explicit ranges and complement groups using the preserved RTL declarations, then reconciles the result to the native instance summary. The FIFO sizing follows the fixed production elaboration in `bridge_top`. The stated tools' report format does not provide individual executed-statement counts for shared lines. See the [audit](../reports/stage4c/coverage_accounting_audit.txt) before interpreting native statement summaries.

The exact commands for the same-run counter trace are in `build/stage4c/production-toggle-reproduction`. From that directory, the `compile.cmd`, `elaborate.cmd`, `simulate.cmd` and `report.cmd` files identify the tool arguments and `trace.tcl` records read-only XSim observations of `/tb_bridge_integrated/dut/u_urx/cnt`. To preserve the retained files, run equivalent commands from a fresh directory and copy `trace.tcl` there first. Compare `COUNTER_TRACE` values in the simulator log with the UART RX instance toggle table. The re-reported legacy UART TX command is in `build/stage4c/legacy-uart-tx-reproduction/report.cmd`.
