# Final project report

## Abstract

A configurable, byte-oriented bridge converts traffic among UART, SPI and I2C across six selectable routes. A shared synchronous internal datapath buffers and dispatches transactions. Verification combines independent pin models, integrated and unit benches, assertions, functional coverage, and virtual Artix-7 implementation at 100 MHz.

## Introduction, problem and objectives

Board subsystems often expose different low-speed serial protocols. The objective was to translate selected byte streams while keeping configuration deterministic, retaining ordering, and reporting rejected traffic and protocol errors. The scope covers an educational one-byte bridge and virtual FPGA characterization. Physical electrical interoperability remains future work.

## Architecture and register configuration

UART provides 8N1 transmission and reception. SPI supports all four CPOL/CPHA settings for master egress and slave ingress. I2C implements addressed write-byte transfers with ACK/NACK and drive-low/release signalling. A router selects one ingress and sink. An eight-byte first-word-fall-through FIFO stores data in arrival order. The controller captures the next byte, starts the selected sink, and waits for completion. The host programs eight register addresses, with lock and sticky reporting providing explicit busy/error semantics.

Reset assertion is asynchronous, with release synchronized by two registers into the common clock domain. Separate two-register pairs sample each asynchronous protocol input before edge detection or protocol state. [Architecture](final_architecture.md) · [Programming manual](register_reference.md)

## Verification methodology

Unit benches check individual behavior. Independent source/target pin models and a scoreboard test framing, payload, ordering, errors, state boundaries and maximum dividers. Directed tests cover configuration locking and flush/clear priority. Bind assertions govern invariants and completion obligations. The mandatory functional coverage inventory accounts for 1,731 bins. Qualified structural coverage remains blocked by XSim/XCRG accounting anomalies. [Verification architecture](final_verification_architecture.md) · [Requirements evidence](requirements_traceability_matrix.md)

## Synthesis, implementation and timing

The non-project Vivado flow elaborates the RTL, synthesizes with the validated reference clock, then optimizes, places and routes for `xc7a35tcpg236-1`. The 100 MHz reference has 344 LUTs, 298 FFs and 641 routed nets. Its slow-corner setup slack is +3.118 ns and fast-corner hold is +0.122 ns. Downstream recovery and removal are +4.965 ns and +0.768 ns. Pin regression compares decoded results across RTL and the netlists. Selected min/max SDF simulations probe reset, configuration and protocol recovery with checks enabled. [Fresh implementation evidence](../reports/stage8/reference_timing_summary.rpt)

## Frequency, latency, throughput and power

Stage 7 found the 145–146 MHz fixed-route boundary and a separate 150 MHz timing-closed implementation with reduced pin verification. The official reference is 100 MHz. The measured six-route single-byte latency and burst throughput are in the [performance table](../README.md#protocol-performance). The 100 MHz vectorless estimate was 80 mW at Low confidence. SAIF activity estimates were 70 mW idle and 72–73 mW active, with partial mapping and probabilistic activity for remaining nets. [Historical power and timing](stage7_performance_characterization.md)

## Engineering corrections and final results

The migration resolved production issues with directed evidence, including the downstream I2C reset-release removals reproduced in Stage 6B-R and addressed by shared synchronized release. The preserved reset studies record the residual first-stage and assertion-edge diagnostics. Final measured results and checks are in the [sign-off](final_engineering_signoff.md). Historical independent check counts remain separate from release reruns.

## Applications, limitations and future deployment

The project demonstrates sampled serial bridging, FIFO flow control, status reporting and FPGA implementation methodology. Board integration requires validated pins, external timing, open-drain electrical integration, physical CDC/reset review and hardware power measurements. [Remaining limitations](known_limitations.md) · [Hardware qualification plan](future_hardware_validation.md)

## Conclusion and reproduction

Use Vivado/XSim 2026.1 Build 6511674 and the commands in the [README](../README.md). The virtual evidence and release disposition are preserved in [Stage 8 results](../reports/stage8/final_project_signoff.txt).
