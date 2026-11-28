# Resume and interview summary

**Proposed resume bullet.** Designed and verified a configurable Verilog/SystemVerilog bridge spanning six UART, SPI and I2C conversion routes. Automated XSim scoreboarding, bind assertions and Vivado implementation for a 100 MHz Artix-7 reference, matching 2,853 decoded pin records across RTL and functional netlists.

**Interview topics**

- Explain how an eight-entry FIFO separates ingress acceptance from sink service, and how overload responses differ for UART/SPI and I2C.
- Walk through configuration locking, synchronous writes and the priority of new errors over sticky clear.
- Explain asynchronous reset assertion, synchronized release, and what SDF evidence showed at model-level clock edge boundaries.
- Distinguish the 145–146 MHz fixed-route bracket from a freshly placed and routed 150 MHz internal timing point.
- Distinguish simulated payload rates, STA path margins, physical validation, and vectorless or SAIF power estimates.
- Explain how functional coverage closure and a structural coverage tool anomaly can coexist.
