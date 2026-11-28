# Proposed virtual FPGA release notes

This proposed release consolidates the migration from the original EDA Playground sources to a modular Vivado/XSim workflow. It preserves original root files, adds a sixteen-scenario integrated scoreboard suite, documents the reset-hardening design, and includes reproducible non-project synthesis and routing. Characterization distinguishes historical 100 MHz reference evidence, experimental 150 MHz internal closure, simulated protocol throughput and modeled power.

The release includes a six-route demonstration, programmer documentation, evidence traceability and integrity manifests. The reference is 100 MHz. Structural coverage qualification is deferred. Physical pin constraints, electrical timing, CDC and reset qualification, hardware Fmax and electrical power remain open. [Known limitations](known_limitations.md)

Git exports omit four archived Stage 1 and Stage 2 probe logs with host metadata. Their committed bytes remain preserved for historical audit. Stage 8 compact reports omit machine identifiers. Native simulator and implementation outputs remain local under the ignored build directory.
