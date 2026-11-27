# Stage 2 design improvements

The modular bridge now locks configuration during locally observed selected ingress and while data is in flight. Existing STATUS and CTRL semantics, six conversion routes, invalid mode storage, FIFO boundaries and external ports are preserved. See the [write arbitration contract](configuration_lock_contract.md).

SPI master asynchronously resets SCLK to zero for either CPOL. When reset releases, IDLE assigns the configured polarity. If start coincides with a needed polarity change, the request is accepted, busy asserts, and CS remains high for that alignment clock. CS asserts one clock later. For an already aligned bus, CS asserts on the original start edge. Selected SCLK waveform timing is unchanged. Reset aborts the transfer and releases CS; a CPOL=1 transfer can see SCLK fall concurrently with reset-driven deselection. Reset is outside the normal byte timing contract.

The four RTL modules that receive asynchronous inputs carry attributes only on the genuine synchronizers. See [CDC and external timing](cdc_and_timing_assumptions.md).

The original root source files and legacy assertions remain the reference. The Stage 1 extraction check remains available at commit f0a048c. Stage 2 original integrity and approved deltas are recorded separately. Only the isolated SPI master was synthesized for diagnostic comparison. Full bridge synthesis, implementation, hardware and configuration-aware completion assertions remain future work.
