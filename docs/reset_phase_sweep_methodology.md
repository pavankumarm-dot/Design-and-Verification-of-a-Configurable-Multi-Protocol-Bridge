# Reset phase sweep methodology

The historical smoke uses the preserved routed timing Verilog, max SDF triplets and a 1 ps simulator resolution. At the input, 300 ns is a falling edge and 305 ns is a rising edge. Annotated reset and clock paths arrive later at each primitive. Commands, logs and WDB files are saved together.

The sweep drives reset release by nonblocking assignment at 40 offsets across a 10 ns input period. Extra samples at 50 ps spacing surround intervals whose endpoint instance sets differ. Each launch checks the annotation marker, simulator completion and pin-level reset defaults and configuration write/readback. Extra pulses vary the assertion phase. Corrected sweeps repeat the same cases at the min and max triplets. An additional case asserts reset during a UART-to-SPI transfer and reasserts before release finishes.

Unknown observations are from public pins. Vivado's generated timing models may suppress notifier-driven X values on specific primitives. Resolved waveforms and a finite phase sweep cannot establish an analog metastability aperture.
