# Configurable Multi-Protocol Bridge

This RTL bridge converts byte traffic between UART, SPI and I2C using protocol pins, a configuration register bank and an eight-byte FIFO. It supports six source/destination combinations.

## Verification and migration

- The original EDA Playground SystemVerilog project and monolithic design.sv are preserved at repository root. Historical Xcelium results are described in the [Stage 0 audit](docs/stage0_audit.md).
- Vivado XSim 2026.1 reproduced the original two-seed regression in Stage 0. Stage 1 extracts eleven RTL modules and runs the original class-based testbench against both source configurations. See the [Stage 1 report](reports/stage1/stage1_summary.txt).
- To reproduce the Windows regression, run scripts\run_xsim.cmd. The [workflow](docs/regression_workflow.md) describes tool path overrides, parser tests and temporary project creation.

The original scope includes single-byte I2C writes, no clock stretching, fixed SPI slave reply 0x00, UART 8N1 and no transfer timeout. The [issue register](docs/design_issue_register.md) tracks ingress lock, SPI reset, assertion range and CDC work. Full bridge synthesis, implementation and FPGA hardware testing remain pending.

Stage 2 applies targeted configuration locking and SPI reset changes to the modular RTL. See [design improvements](docs/stage2_design_improvements.md), [unit verification](docs/stage2_unit_verification.md), and the [measured results](reports/stage2/stage2_summary.txt).

Stage 3 adds independent integrated pin-level verification. See [test plan](docs/integrated_test_plan.md), [measured results](reports/stage3/stage3_summary.txt), and [performance](docs/bridge_performance_analysis.md).

Stage 4: PARTIAL — functional and assertion verification passed; structural coverage reporting deferred due to license restriction. Synthesis preparation is conditionally approved. Complete verification sign-off remains open. See [coverage deferral](docs/structural_coverage_limitation.md) and [sign-off](docs/verification_signoff.md).

Stage 4B recovered all 29 preserved structural coverage reports with licensed XCRG. Verification remains **PARTIAL** pending a defensible complete RTL coverage union and gap closure. See [Stage 4B evidence](docs/stage4b_structural_coverage_recovery.md).

Stage 4C reproduced native coverage accounting limitations with licensed XCRG. Full structural verification sign-off is **BLOCKED**. See the [Stage 4C audit](docs/stage4c_unified_structural_coverage.md) and [sign-off](docs/stage4c_verification_signoff.md).

Stage 5 passed default Artix-7 synthesis and paired RTL/functional-netlist verification. The Stage 4 structural coverage issue remains open. See [Stage 5 results](docs/stage5_full_rtl_synthesis.md).

Stage 6 passed virtual implementation, constrained routed timing and three-way functional comparison. Board deployment and structural coverage remain open. See [Stage 6 results](docs/stage6_fpga_implementation.md).

The Stage 6B-R modular revision adds shared asynchronous-assertion, synchronous-release reset. See the [reset hardening workflow](docs/reset_hardening_workflow.md) and [stage review](docs/stage6br_reset_signoff.md).

Stage 7 reproduced the virtual 100 MHz reference, measured all six conversion routes and estimated FPGA power using Vivado and XSim 2026.1. The original route passed through 145 MHz, and a fresh experimental implementation met internal timing at 150 MHz. The official reference remains 100 MHz. See the [characterization overview](docs/stage7_performance_characterization.md) and [engineering sign-off](docs/stage7_performance_signoff.md).
