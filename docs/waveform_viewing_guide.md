# Viewing Stage 3 waveforms

The waveform manifest links each scenario to its ignored VCD, actual invocation and log. Open a VCD with a waveform viewer, or run the scenario in Vivado XSim with the documented executable, enable probes via Vivado's Tcl log_wave, and reopen the resulting WDB via open_wave_database. The VCD is the captured evidence from the stage runs.

    & .\scripts\run_integration_tests.ps1 -Tests smoke,fifo,arbitration,errors,reset -Waves

Start with tb_bridge_integrated signals clk, rst_n, cfg_we, cfg_addr, cfg_wdata, cfg_rdata, uart_rxd, uart_txd, spi_s_cs_n, spi_s_sclk, spi_s_mosi, spi_s_miso, spi_m_cs_n, spi_m_sclk, spi_m_mosi, sscl, ssda, mscl and msda. Under dut, inspect mode, cfg_rej, src_valid, fifo_count, fifo_rd, sink_start, sink_busy, sink_done and xfer_done; use u_ctl.state and u_ctl.err_* for white-box diagnostics. Bus SDA is the resolved signal. SCL/SDA release controls are separate pins.

For a bounded WDB capture, open the built integrated snapshot in XSim from its run directory, pass the same CASE and SEED arguments, log the relevant signals with log_wave and use a finite run time. The maximum-divider suite runs with waveform logging off.
