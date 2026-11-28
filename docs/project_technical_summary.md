# Project technical summary

**Design and Verification of a Configurable Multi-Protocol Bridge Using Verilog and SystemVerilog**

The twelve-module bridge routes bytes across six UART, SPI and I2C conversion modes. It uses an eight-byte FIFO, synchronous host programming, sticky error reporting and a shared two-stage reset synchronizer. The reproducible virtual target is an Artix-7 `xc7a35tcpg236-1` at 100 MHz.

Verification uses nine unit benches, sixteen integrated scenarios, five deterministic random seeds, all 256 byte values on each route, 49 enhanced cases with 28 activated rules, and 1,731 mandatory functional bins. The reference pin comparison matches 2,853 decoded records across RTL and functional netlists. Repeat runs preserve the independent historical check count of 42,075.

The 100 MHz reference uses 344 LUTs and 298 flip-flops. It has +3.118 ns setup slack and +0.122 ns hold slack. The fixed-route sweep passed 145 MHz and failed 146 MHz. A separately implemented 150 MHz candidate met internal timing and passed reduced pin verification. Vivado estimated 80 mW at the reference under vectorless assumptions, and 70 mW idle / 72–73 mW active under simulation-derived activity.

The project is an academic virtual FPGA verification release. Structural coverage qualification and physical board deployment remain open. [Engineering report](final_project_report.md)
