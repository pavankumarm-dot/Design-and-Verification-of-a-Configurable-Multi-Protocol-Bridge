# Design and Verification of a Configurable Multi-Protocol Bridge Using Verilog and SystemVerilog

A byte-oriented FPGA bridge connects UART, SPI and I2C interfaces with six selectable conversion routes. The project demonstrates independently checked serial protocol behavior, deterministic configuration, buffering, reset hardening and reproducible Artix-7 implementation.

![Bridge architecture](docs/figures/bridge_architecture.svg)
![Protocol data flow](docs/figures/protocol_dataflow.svg)

## Design

- UART 8N1, SPI master/slave with all four CPOL/CPHA settings, and addressed 7-bit I2C write transfers.
- Eight-entry, eight-bit FIFO, ingress-aware configuration locking and sticky error/status flags.
- Shared two-stage reset release plus seven protocol input synchronizer pairs.
- Twelve production RTL modules. `bridge_top` integrates the six protocol engines, configuration registers, FIFO, router, controller and reset synchronizer. [Architecture and hierarchy](docs/final_architecture.md)

The configuration addresses 0–7 expose MODE, BAUD_DIV, SPI_CFG, SPI_CLK_DIV, I2C_ADDR, I2C_CLK_DIV, CTRL and STATUS. Program them while the source is quiet and the bridge is drained. [Register reference](docs/register_reference.md) · [Programming examples](docs/protocol_configuration_examples.md)

## Verification and virtual FPGA results

Independent SystemVerilog pin drivers and decoders compare payload, route, order, status and timing. Assertions track invariants and completion obligations. Functional coverage is recomputed from observed mandatory bins. The historical accounting includes 3,537 unit checks, 36,518 integrated checks, 49 enhanced cases with 28 activated rules and 1,731 mandatory bins. The Stage 8 sign-off records fresh results separately.

| Reference metric | Result |
| --- | --- |
| FPGA / official clock | xc7a35tcpg236-1 / 100 MHz |
| Routed resource use | 344 LUTs, 298 FFs, 641/641 routable nets |
| Internal setup / hold | +3.118 ns / +0.122 ns |
| Downstream reset recovery / removal | +4.965 ns / +0.768 ns |
| Pin regression | 13 cases per design, 2,853 matching decoded records |
| Stage 7 fixed-route frequency boundary | Pass 145 MHz, fail 146 MHz |
| Stage 7 fresh experimental implementation | 150 MHz, +0.403 ns setup, +0.108 ns hold, reduced pin suite |
| Stage 7 estimated power | Vectorless 80 mW at 100 MHz and 85 mW at 150 MHz, Low confidence |
| Stage 7 SAIF power estimate | 70 mW idle and 72–73 mW active, partial activity mapping |

[Release engineering sign-off](docs/final_engineering_signoff.md) · [Stage 7 measurements](docs/stage7_performance_characterization.md)

## Protocol performance

Stage 7 simulated results at 100 MHz. Default single-byte profiles and lossless burst profiles use the documented configuration and ingress pacing. The burst value is in decimal kB/s.

| Route | Single-byte latency | 32-byte lossless throughput |
| --- | ---: | ---: |
| UART to SPI | 3.013 µs | 607.19 kB/s |
| SPI to UART | 2.673 µs | 541.71 kB/s |
| UART to I2C | 7.893 µs | 122.07 kB/s |
| I2C to UART | 5.793 µs | 169.97 kB/s |
| SPI to I2C | 7.393 µs | 135.67 kB/s |
| I2C to SPI | 5.633 µs | 170.11 kB/s |

[Measurement definitions and plots](docs/protocol_performance_analysis.md)

## Reproduce from Windows CMD

The tested environment uses Vivado and XSim 2026.1 Build 6511674 at `P:\AMDDesignTools\2026.1\Vivado`, its installed Artix-7 support, Windows PowerShell, Python 3.10 and Git. Use the repository root on the P drive. A licensed Vivado installation is required for the applicable tool features.

```cmd
scripts\run_demo.cmd
scripts\run_stage8.cmd waves
scripts\run_stage8.cmd unit
scripts\run_stage8.cmd integrated
scripts\run_stage8.cmd regression
scripts\run_stage8.cmd reference
scripts\run_stage8.cmd pins
scripts\run_stage8.cmd sdf
scripts\run_stage8.cmd negative
scripts\run_stage8.cmd report
```

Run the baseline-dependent audits with the historical on-drive artifacts present. This repository preserves compact reports and provenance. Large native checkpoints, databases, SDF and waveform files reside in ignored local builds. [Demo guide](docs/demo_guide.md) · [Verification workflow](docs/regression_workflow.md)

## Repository and documentation

| Path | Contents |
| --- | --- |
| Root SystemVerilog files | Frozen original EDA Playground design and verification |
| `rtl/` | Corrected modular production design |
| `verification/vivado/` | Migrated XSim unit, integration, assertion, reset and demo sources |
| `constraints/` | Validated 10 ns virtual reference clock |
| `scripts/` | CMD, PowerShell, Tcl and Python reproduction entry points |
| `reports/` | Historical and final compact evidence |
| `docs/` | Architecture, manuals, requirements, performance and release documentation |

[User guide](docs/user_guide.md) · [Interface reference](docs/interface_reference.md) · [Traceability](docs/requirements_traceability_matrix.md) · [Final project report](docs/final_project_report.md) · [Proposed release notes](docs/release_notes.md)

Qualified structural coverage remains blocked due to XSim/XCRG accounting anomalies. Physical Basys 3 pin assignments, external timing, CDC/reset qualification and hardware Fmax or electrical power measurements remain open. The 150 MHz point is experimental. [Known limitations](docs/known_limitations.md) · [Future hardware validation](docs/future_hardware_validation.md)
