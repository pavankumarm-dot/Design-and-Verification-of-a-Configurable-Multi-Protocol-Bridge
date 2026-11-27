# Pre-synthesis verification sign-off

The verification matrix in reports/stage4/verification_signoff.txt links route, protocol, FIFO, arbitration, reset and error requirements to measured unit, integrated and assertion evidence. Original functional coverage remains separate from integrated coverage and assertion activation.

Stage 4: PARTIAL — functional and assertion verification passed; structural coverage reporting deferred due to license restriction. Synthesis preparation is conditionally approved with the limitation documented. Complete verification sign-off remains open pending native reporting and uncovered-item review. See [coverage deferral](structural_coverage_limitation.md). Select a target and define clocks and I/O constraints in the later implementation flow. The CDC attributes and simulation phase trials do not establish hardware timing or metastability behavior.

UART parity, I2C read, repeated START, multi-byte master writes, clock stretching, programmable SPI slave reply at the bridge interface, automatic retry and hardware timeout are outside the implemented verification scope. Physical metastability, board bring-up and physical timing closure remain separate work. No permanent FPGA part or pin assignments are selected here.

Stage 4B update (2026-11-27). See the [current sign-off](stage4_final_verification_signoff.md).
