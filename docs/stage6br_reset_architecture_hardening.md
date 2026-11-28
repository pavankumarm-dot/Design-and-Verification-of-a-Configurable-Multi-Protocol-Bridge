# Stage 6B-R reset architecture hardening

The Stage 6 baseline distributed external reset directly to 296 asynchronous sequential pins. Vivado XSim 2026.1 reproduced its three historical I2C slave removal diagnostics at 300 ns. The wider phase sweep also found failures in other production modules. The corrected revision changes the production manifest from 11 to 12 modules and distributes reset from a shared two-stage synchronizer.

See the [architecture](reset_synchronizer_architecture.md), [verification plan](reset_verification_plan.md), [timing analysis](reset_release_timing_analysis.md) and [workflow](reset_hardening_workflow.md). Stage 6 evidence remains the baseline for comparison.
