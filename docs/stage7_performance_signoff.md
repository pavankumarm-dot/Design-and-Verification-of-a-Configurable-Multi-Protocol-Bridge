# Stage 7 performance sign-off

The machine-readable gate records the overall and per-section disposition. The evidence supports internal timing closure and simulated protocol performance for the virtual FPGA. It retains 100 MHz as the official reference and documents 150 MHz as the highest passing experimental implementation.

The reference regression reran all 13 cases per design, including 1,536 exhaustive conversions, 600 seeded randomized conversions, all maximum-divider routes, reset, error and FIFO conditions. The higher-frequency scope was reduced to 114 deliveries per design with pin checks and reset recovery. The finer 1 ps report resolves up to 100 ps of modeled I/O buffer variation between RTL and the functional netlists. Frame widths, decoded results, and throughput windows matched.

The 150 MHz timing-netlist UART-to-SPI smoke passed all four min/max and initial-release-phase combinations. The min model recorded three downstream I2C reset assertion-edge diagnostics and eight asynchronous UART first-stage hold diagnostics per phase. Observable reset recovery and payload checks passed. The repeated assertion context was confirmed by recording the external reset and synchronizer transitions.

Open issues include qualified structural coverage, historical pre-hardening coverage provenance, external timing, NSTD-1/UCIO-1/CFGBVS-1, physical CDC and reset pulse-width assumptions, first-stage reset timing exposure, downstream assertion-edge diagnostics and physical board testing. The project is ready for review of the Stage 7 virtual evidence. Physical qualification remains pending.

- [Engineering summary](../reports/stage7/stage7_summary.txt)
- [Per-stage verdict](../reports/stage7/regression_verdict.json)
- [Negative controls](../reports/stage7/negative_controls.txt)
- [Source integrity](../reports/stage7/source_integrity.txt)
- [Artifact manifest](../reports/stage7/artifact_manifest.csv)
- [Reproduction commands](stage7_characterization_workflow.md)
