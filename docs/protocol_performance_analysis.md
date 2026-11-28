# Protocol throughput and latency

The reference RTL tests use independent UART, SPI and I2C drivers, decoders and a transaction scoreboard. The pin timestamp begins at the first ingress stimulus. The source-model end includes its frame guard intervals. FIFO wait is RTL acceptance to pop, and scheduling extends from pop to destination request. The destination pin start and completion use protocol-specific frame boundaries. UART completion is reconstructed at the end of the 8N1 stop bit. Reset startup is excluded from latency.

At 100 MHz the measured destination framing validates UART baud at clock/divider, SPI SCLK at clock/(2×divider) and I2C SCL at clock/(4×divider). A UART byte occupies ten bit times, one SPI byte occupies 18 divider cycles from select through deselect, and the I2C test's address, ACKs, byte and STOP span 77 divider cycles. Master raw clocks quantify pin behavior. SPI and I2C ingress speeds came from independent external drivers. The results establish no external device compatibility or I2C compliance claim.

| Route | Default single latency (µs) | 32-byte burst (decimal kB/s) |
| --- | ---: | ---: |
| UART to SPI | 3.013 | 607.19 |
| SPI to UART | 2.673 | 541.71 |
| UART to I2C | 7.893 | 122.07 |
| I2C to UART | 5.793 | 169.97 |
| SPI to I2C | 7.393 | 135.67 |
| I2C to SPI | 5.633 | 170.11 |

The lossless tests use offered rates that fit the selected service rates. UART to I2C uses UART divider 80 for the 32-byte lossless case. SPI to I2C uses a 360 ns external SPI half-period in that case. Each controlled overload round offered 12 bytes and delivered nine, including the byte already in service. The other three bytes were dropped or met a capacity NACK depending on ingress protocol. The separate flush test discarded four queued entries. The additional divider sweep exercises minimum, default and intermediate eight-byte bursts and paced two-byte maximum-divider batches on the same six routes. Maximum-divider deadlines derive from configuration and frame service costs.

- [Pin rate validation](../reports/stage7/protocol_rate_measurements.csv)
- [Latency samples and statistics](../reports/stage7/latency_results.csv)
- [Delivered and steady throughput](../reports/stage7/throughput_results.csv)
- [FIFO occupancy and overload](../reports/stage7/fifo_performance_results.csv)
- [Divider burst samples](../reports/stage7/divider_burst_results.csv)
- [Clock frequency and divider comparisons](../reports/stage7/performance_frequency_comparison.csv)

![Throughput across divider profiles](../reports/stage7/burst_throughput_by_divider.svg)
