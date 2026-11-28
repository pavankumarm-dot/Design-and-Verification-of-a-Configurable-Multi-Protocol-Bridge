# RTL source manifest

scripts/rtl_sources.tcl defines repo_root and rtl_sources using the manifest location. It validates the existence and location of twelve distinct production files.

    uart_tx uart_rx spi_master spi_slave i2c_master i2c_slave
    fifo config_register protocol_router bridge_controller reset_synchronizer bridge_top

The CLI uses scripts/export_rtl_sources.tcl to resolve the same list through Vivado Tcl. scripts/create_project.tcl sources the manifest directly. Source groups are mutually exclusive: the reference configuration compiles only design.sv and the modular configuration compiles only the manifest RTL. Both compile testbench.sv as a second compilation step with the repository root include path.

There are no compiler directives or time-dependent statements in the original RTL. No RTL timescale, macro or shared compilation-unit declaration needed to be moved. The original testbench continues to establish 1ns/1ps and textually include interface, transaction, generator, driver, monitor, scoreboard, environment, directed, test and assertions in that order.

At the Stage 1 extraction revision, scripts/check_source_equivalence.ps1 compares each extracted source with the corresponding contiguous segment, including its preceding comments, and compares concatenated RTL with the original. Only CRLF versus LF is normalized for the extracted comparison. The original file integrity check uses raw SHA-256 against the Stage 0 Windows baseline.
