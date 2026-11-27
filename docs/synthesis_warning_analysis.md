# Synthesis warning analysis

Default synthesis produced one warning, `Synth 8-7129` for unused SPI master MISO at the bridge boundary. The sampled return byte is unconsumed and the input port remains. The Stage 2 SPI master SCLK reset maps to an FDCE asynchronous clear, with CPOL applied in idle through the D path. The functional matrix passed both polarities and phases.

Methodology reports 52 external delay warnings under the reference XDC. [Warning inventory](../reports/stage5/synthesis_warnings.csv)
