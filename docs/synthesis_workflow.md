# Synthesis workflow

Run from the repository root on Windows with Python 3 and the installed Vivado 2026.1 Build 6511674.

```powershell
cmd /d /c scripts/run_stage5_pre_synthesis.cmd
cmd /d /c scripts/run_stage5_synthesis.cmd
$synth = (Get-ChildItem build/stage5 -Directory -Filter synthesis-* |
    Sort-Object LastWriteTime | Select-Object -Last 1).FullName
python -B scripts/read_stage5_synthesis_reports.py $synth reports/stage5
$cases = 'smoke','exhaustive','matrix','burst','fifo','modes','arbitration','errors','reset','random','maximum'
& scripts/run_stage5_post_simulation.ps1 -SynthesisRun $synth -Design RTL -Cases $cases
& scripts/run_stage5_post_simulation.ps1 -SynthesisRun $synth -Design Netlist -Cases $cases
```

Pass the printed simulation directories to `python -B scripts/compare_stage5_post_results.py <RTL directory> <netlist directory> reports/stage5`. Run `scripts/test_stage5_post_runner.ps1 -SynthesisRun <synthesis directory> -SuccessfulNetlistSmoke <netlist smoke log>` for the deliberate runner failures.

The non-project flow sources the production manifest and clock-only reference XDC, elaborates, runs default synthesis and saves the DCP. A separate process checks the checkpoint part, logical top and period before running `write_verilog -mode funcsim`. Native logs and exact commands stay under the ignored build tree. Compact native report copies omit the host header.

The flow sets process-local `XILINX_LOCAL_USER_DATA=NO` and directs TEMP/TMP onto P:. The initial Tcl Store launch failures are retained. Actual synthesis checked out the Synthesis feature for the target part.
