# Reset and external timing contract

External rst_n is active low. Assert it long enough for both synchronizer flops and all downstream asynchronous endpoints to meet the device pulse-width requirements after routing and skew. The host uses a reset pulse of at least 40 ns as its initialization contract. A subcycle board-level minimum requires the routed and board electrical pulse-width budget.

Assertion clears functional state without waiting for a clock edge. When the clock is stopped, the bridge remains in reset after external deassertion until qualifying clock edges resume. RTL releases effective reset after the second qualifying rising edge. Functional registers first sample inputs at the next edge. A near-edge external release can change the physical latency. The circuit reduces the release risk and retains finite metastability probability.

Keep configuration writes and every protocol input inactive through reset. Once clk is stable, allow five rising edges after releasing rst_n before beginning configuration. Initialize the desired mode and dividers before the first transaction. If a host cannot establish that the bridge has initialized, hold it quiet and retry initialization. Repeat the same sequence after any reassertion.

Reset cancels interrupted transfers and invalidates FIFO contents. The host and external peers must abandon partial frames and return their buses to idle before restarting. UART TX idles high. SPI master CS idles high and SCLK and MOSI reset low. SPI slave MISO resets low. I2C open-drain outputs release. MODE, BAUD_DIV, SPI format, SPI_CLK_DIV, I2C_ADDR and I2C_CLK_DIV reset to 0, 16, 0, 8, 0x42 and 8. STATUS reads 0x0002 with idle inputs and all sticky errors cleared.

The 28 external input bits and 24 external output bits still need board-level timing specifications. Sampled protocol assumptions and physical CDC validation remain applicable. [Historical reset evidence](../reports/stage6/reset_timing_analysis.txt) [Protocol timing](../reports/stage6/protocol_timing_contract.txt)
