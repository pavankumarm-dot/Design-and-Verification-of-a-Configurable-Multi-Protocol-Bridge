# Configurable Multi-Protocol Bridge

This RTL bridge converts byte traffic between UART, SPI and I2C using protocol pins, a configuration register bank and an eight-byte FIFO. It supports six source/destination combinations.

## Verification and migration

- The original EDA Playground SystemVerilog project and monolithic design.sv are preserved at repository root. Historical Xcelium results are described in the [Stage 0 audit](docs/stage0_audit.md).
- Vivado XSim 2026.1 reproduced the original two-seed regression in Stage 0. Stage 1 extracts eleven RTL modules and runs the original class-based testbench against both source configurations. See the [Stage 1 report](reports/stage1/stage1_summary.txt).
- To reproduce the Windows regression, run scripts\run_xsim.cmd. The [workflow](docs/regression_workflow.md) describes tool path overrides, parser tests and temporary project creation.

The original scope includes single-byte I2C writes, no clock stretching, fixed SPI slave reply 0x00, UART 8N1 and no transfer timeout. The [issue register](docs/design_issue_register.md) tracks ingress lock, SPI reset, assertion range and CDC work. Full bridge synthesis, implementation and FPGA hardware testing remain pending.
