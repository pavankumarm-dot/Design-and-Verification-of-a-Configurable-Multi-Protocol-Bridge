# Top-level interface

The port list totals 55 bits. All protocol engines run in the 100 MHz system clock domain. External serial pins enter through the design-specific synchronization and edge logic.

| Signal | Direction | Width | Purpose |
| --- | --- | ---: | --- |
| clk | In | 1 | 100 MHz reference system clock |
| rst_n | In | 1 | Active-low asynchronous external reset |
| cfg_we | In | 1 | Synchronous write request |
| cfg_addr | In | 3 | Register address |
| cfg_wdata | In | 16 | Write value |
| cfg_rdata | Out | 16 | Combinational readback |
| uart_rxd | In | 1 | UART ingress, idle high |
| uart_txd | Out | 1 | UART egress, idle high |
| spi_s_sclk | In | 1 | External SPI slave clock input |
| spi_s_mosi | In | 1 | Slave data input |
| spi_s_cs_n | In | 1 | Active-low slave select |
| spi_s_miso | Out | 1 | Fixed zero response |
| spi_m_sclk | Out | 1 | Master serial clock |
| spi_m_mosi | Out | 1 | Master data output |
| spi_m_cs_n | Out | 1 | Active-low master select |
| spi_m_miso | In | 1 | Master serial data input, received data is unused by the bridge |
| i2c_m_scl_o | Out | 1 | Master SCL drive-low/release control |
| i2c_m_sda_o | Out | 1 | Master SDA drive-low/release control |
| i2c_m_sda_i | In | 1 | Master-bus SDA sensing |
| i2c_s_scl_i | In | 1 | Slave-bus SCL sensing |
| i2c_s_sda_i | In | 1 | Slave-bus SDA sensing |
| i2c_s_sda_o | Out | 1 | Slave SDA drive-low/release control |
| busy | Out | 1 | Controller currently servicing a transfer |

I2C simulation uses a resolved bus with pull-ups. Output controls encode 0 to pull low and 1 to release. Board I/O buffers, pull-ups and electrical timing require a board integration design. Reset asserts asynchronously. Each downstream register receives the shared synchronized release. Hold ingress quiet until the clock runs, reset has released through the two stages and default status is observable.
