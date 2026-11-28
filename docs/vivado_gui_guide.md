# View the demo waveforms

Run `scripts\run_demo.cmd`, then `scripts\run_stage8.cmd waves`. The XSim waveform database contains the clock, active-low reset, host registers, serial pins, and busy/status readback. The console's decoded CSV provides completion times in ns. Compare `cfg_addr`, `cfg_we` and `cfg_rdata` around status checks. For FIFO timing add `dut/fifo_count` and `dut/fifo_rd` in the simulation hierarchy when available. The VCD is retained alongside the WDB under the demo run directory.

For batch work use the project-local commands in the [README](../README.md). No Vivado GUI project is required for the non-project implementation flow.
