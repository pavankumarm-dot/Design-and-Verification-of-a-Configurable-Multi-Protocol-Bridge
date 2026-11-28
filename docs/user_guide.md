# Bridge user guide

Start with [the external port table](interface_reference.md) and [register map](register_reference.md). Run a 100 MHz clock and hold sources quiet through reset and configuration. Assert low reset to clear pending work and sticky status, release with the clock running, wait through synchronized release and confirm the idle defaults. Only accept a new host programming operation after source activity, the handoff and the destination have cleared.

Choose MODE 0 UART to SPI, 1 SPI to UART, 2 UART to I2C, 3 I2C to UART, 4 SPI to I2C or 5 I2C to SPI. Values 6 and 7 disable routing and set the sticky mode error. Follow [one of six programming examples](protocol_configuration_examples.md). The eight-byte FIFO holds queued ingress in order. A dispatched byte occupies the sink separately. Full UART or SPI ingress is lost and sets overflow. An addressed I2C source receives a data NACK under capacity pressure. Poll STATUS for occupancy, sticky outcomes and drain.

UART uses 8N1, with 8-bit payload throughput below raw baud. SPI master clocks at system clock divided by twice the SPI divider. It emits one byte per chip-select frame with start/end overhead. I2C master SCL follows system clock divided by four times the I2C divider. Address, ACK and STOP consume transfer time. The bridge provides neither UART parity nor I2C clock stretching, arbitration or multi-master operation. I2C uses a write-byte path. SPI slave MISO returns zero and SPI master-received data is unused by routing. Physical pin standards, external timing and bus loading require separate qualification.

Run `scripts\run_demo.cmd` for the short full-route simulation. [Demonstration guide](demo_guide.md)
