# Simulation demonstration

Run `scripts\run_demo.cmd` from CMD at the repository root. The demo rebuilds the corrected RTL, executes XSim and records 28 matching decoded bytes. A5, 5A, 00 and FF traverse all six routes. The script also selects four SPI configurations, buffers three UART bytes across an active SPI transfer, observes lock rejection, clears sticky status, injects an incorrect UART stop bit and resets before a final successful transfer.

[Demo result CSV](../reports/stage8/demo_results.csv) · [Summary](../reports/stage8/demo_summary.txt) · [Vivado waveform guide](vivado_gui_guide.md)
