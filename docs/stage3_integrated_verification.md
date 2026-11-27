# Stage 3 integrated bridge verification

Stage 3 exercises the committed Stage 2 bridge without editing RTL, original source or historical verification. A separate SystemVerilog top drives the external protocol and register interfaces. Retained logs contain checked results, transaction accounting, occupancy, coverage bitmaps and performance timestamps. This is a simulation study at a 10 ns system clock.

Use the [test plan](integrated_test_plan.md), [architecture](integrated_verification_architecture.md), [coverage model](integrated_coverage_model.md), [performance analysis](bridge_performance_analysis.md) and [waveform guide](waveform_viewing_guide.md). The [stage summary](../reports/stage3/stage3_summary.txt) records the measured verdict and evidence inventory.

The production completion assertion and original functional covergroups still run through the separate legacy runner. The maximum-divider integrated scenario has its own derived deadlines and does not instantiate the legacy SVA module. Stage 4 retains production assertion and RTL code coverage work.
