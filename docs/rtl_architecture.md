# Modular RTL architecture

All child modules run on the same system clk. Active-low asynchronous reset initializes protocol and control state. The FIFO resets pointers and leaves data storage uninitialized. External SCLK/SCL are sampled inputs or generated outputs.

| Instance under bridge_top | Module | Role |
|---|---|---|
| u_reset | reset_synchronizer | Condition external reset release for the clk domain |
| u_cfg | config_register | MODE, dividers, CPOL/CPHA, I2C address and status decode |
| u_fifo | fifo | Eight byte, first-word-fall-through queue with wrap-bit pointers |
| u_rt | protocol_router | Select source and destination, qualify I2C readiness |
| u_ctl | bridge_controller | IDLE pop, START pulse, WAIT for done and sticky status |
| u_urx | uart_rx | Synchronize and sample 8N1 ingress, flag invalid stop |
| u_utx | uart_tx | Shift 8N1 egress using baud divider |
| u_ss | spi_slave | Oversample external SPI and capture MSB-first ingress |
| u_sm | spi_master | Generate CS, SCLK and MOSI for all four edge modes |
| u_im | i2c_master | Generate one-byte writes and sample address/data ACK |
| u_is | i2c_slave | Match write address, capture data and ACK when ready |

The ingress engine emits a valid pulse, the router selects the corresponding byte, the FIFO buffers it, and the controller launches the selected sink. The FIFO drops UART or SPI writes when full. The I2C slave instead NACKs a data byte when the FIFO is full. I2C lines are represented as release or pull-low controls; the original testbench resolves them with tri1 pull-ups. A physical wrapper needs appropriate pad buffers and pull-ups.

Modes 0 through 5 select UART to SPI, SPI to UART, UART to I2C, I2C to UART, SPI to I2C and I2C to SPI respectively. Modes 6 and 7 latch and disable routing. The register map, complete top-level port list and detailed timing architecture are in [Stage 0 RTL audit](stage0_audit.md).

The original limits remain: SPI slave reply fixed to 00, UART without parity, no I2C clock stretching, no transfer timeout, and verified I2C traffic limited to single-byte writes.

Stage 2 extends the configuration lock to observed selected ingress and queued data. SPI master reset now holds SCLK at zero until normal clocked operation establishes idle polarity. The [Stage 2 design report](stage2_design_improvements.md) identifies the internal interfaces and synchronous arbitration.

The Stage 6B-R reset synchronizer consumes external rst_n and drives the nine functional reset consumers in the existing clk domain. [Reset architecture](reset_synchronizer_architecture.md)
