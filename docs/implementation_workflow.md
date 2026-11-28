# Implementation workflow

Run from the project root with Vivado 2026.1 at the existing tool path. Preserve any previous build/stage6 output before intentionally repeating a phase.

```powershell
cmd /d /c scripts/run_stage6_implementation.cmd validate
cmd /d /c scripts/run_stage6_implementation.cmd place
cmd /d /c scripts/run_stage6_implementation.cmd route
cmd /d /c scripts/run_stage6_implementation.cmd reports
python -B scripts/check_stage6_implementation.py build/stage6/implementation reports/stage6
$cases = 'smoke','exhaustive','matrix','burst','fifo','modes','arbitration','errors','reset','random','maximum'
$routed = (& scripts/run_stage5_post_simulation.ps1 -BuildStage stage6 -Design Netlist -SynthesisRun build/stage6/implementation -Cases $cases)[1]
python -B scripts/compare_stage6_results.py $routed build/stage6/comparison-new reports/stage6
& scripts/run_stage6_timing_smoke.ps1 build/stage6/implementation -ResetOffset 0
& scripts/run_stage6_timing_smoke.ps1 build/stage6/implementation -ResetOffset 5
& scripts/test_stage6_tools.ps1
python -B scripts/test_stage6_negative.py build/stage6/implementation "$routed/smoke-1.log" build/stage6/fixtures-new
```

Validate checks the Stage 5 manifest and checkpoint identity. Place includes default optimization and placement; review its estimated timing before routing. Reports reopens the routed DCP and exports both functional and timing Verilog with separate SDF. The offset-zero timing smoke is expected to report removal violations and fail its log gate. The offset-five smoke is expected to pass on the retained model. The native invocation logs are kept on P under build/stage6.
