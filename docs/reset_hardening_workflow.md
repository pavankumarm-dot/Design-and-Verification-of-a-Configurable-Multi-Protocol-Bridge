# Reset hardening workflow

Use Vivado and XSim 2026.1 from the P drive. Run from the repository root.

```cmd
scripts\run_stage6br.cmd baseline-smoke
scripts\run_stage6br_reset_sweep.cmd
scripts\run_stage6br.cmd regression
scripts\run_stage6br.cmd implementation
scripts\run_stage6br.cmd sweep build\stage6br\implementation-<id>
scripts\run_stage6br.cmd pin build\stage6br\implementation-<id>
```

The implementation runner requires a passing RTL gate and outputs a fresh build directory. The timing and pin runners use that directory. The generated timing netlist and SDF stay under the build tree.

To reproduce Stage 5 or Stage 6 on their published RTL, use the preserved pre-correction checkout at commit 5b13547 and the corresponding historical workflow. Stage 1 byte-equivalence checks apply to the extraction revision documented in the Stage 1 report. The standalone original-root path still compiles design.sv and the original testbench.

The completed run is under build/stage6br/implementation-829632ab59d449c780289edf6150957a. The native launch commands and their outputs are indexed in the artifact manifest. The following commands repeat the corrected run's timing probes and controls against that checkpoint.

```powershell
$impl = 'build/stage6br/implementation-829632ab59d449c780289edf6150957a'
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/run_stage6br_original_smoke.ps1 -Implementation $impl -Corrected
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/run_stage6br_corrected_sweep.ps1 -Implementation $impl -Parallel 6
& scripts/run_stage6br_mapped_observation.ps1 -Implementation $impl -Phases 0,3750,4000,4250,4500,5000
& scripts/run_stage6br_negative.ps1 -Implementation $impl -Smoke build/stage6br/post-Netlist-696bcb71ecbb46a0a19cbc76c4131deb/smoke-1.log
& scripts/check_stage6br_integrity.ps1 -Implementation $impl
python -B scripts/write_stage6br_manifest.py
```

Run the pin wrapper before the control command when reproducing in a fresh workspace. Use the new routed pin run's smoke-1.log in that command.
