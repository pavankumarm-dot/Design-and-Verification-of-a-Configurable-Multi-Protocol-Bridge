# Reproduce Stage 7

Use the committed Stage 6B-R baseline and its on-drive native artifacts. Run from `P:\INTERNSHIP_PROJECT` with Vivado 2026.1 Build 6511674 and its accompanying XSim, plus Python and PowerShell. The original routed checkpoint comes from the committed Stage 6B-R manifest. Recheck the historical artifact hashes before characterization, and check the remote branch heads using GitHub or Git if available.

From CMD:

```cmd
scripts\run_stage7.cmd starting-state
scripts\run_stage7.cmd reference
scripts\run_stage7.cmd fixed
scripts\run_stage7.cmd implement
scripts\run_stage7.cmd inspect
scripts\run_stage7.cmd performance
scripts\run_stage7.cmd divider-bursts
scripts\run_stage7.cmd activity
scripts\run_stage7.cmd regression
scripts\run_stage7.cmd high
scripts\run_stage7.cmd sdf
scripts\run_stage7.cmd negative
scripts\run_stage7.cmd final-integrity
scripts\run_stage7.cmd report
```

The starting-state command expects a clean tree at the Stage 6B-R revision. For independent replay from the Stage 7 changes, preserve the original `starting_state.txt` as provenance and use the final-integrity check. Timing points are isolated by mode and frequency. Per-attempt simulation directories preserve diagnostics. Detailed native reports are under `build/stage7`; compact and sanitized copies, CSVs and plots are under `reports/stage7`.

The CMD fixed points are 100, 110, 120, 130, 140, 145, 146, 150 and 160 MHz. Fresh implementation points are 125, 140, 145 and 150 MHz. The high command compares the reference, 145 MHz and 150 MHz at fixed and adjusted dividers. The SDF command uses min and max at two initial release phases for the 150 MHz experiment. Timing checks remain enabled.
