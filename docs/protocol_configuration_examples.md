# Protocol configuration examples

With sources quiet and FIFO empty, assert and release reset, verify STATUS equals 0x0002, then perform addresses 1–5 and 0 in the order shown. Each cell is a hexadecimal write to the column address. Read back addresses 0–5 before starting ingress. SPI mode bits are CPHA:CPOL in the raw register, so standard modes 0, 1, 2 and 3 map to raw values 0x0, 0x2, 0x1 and 0x3.

| Route | 1 BAUD | 2 SPI | 3 SPI_DIV | 4 I2C_ADDR | 5 I2C_DIV | 0 MODE |
| --- | --- | --- | --- | --- | --- | --- |
| UART → SPI | 0364 | 0000 | 0032 | 0042 | 00FA | 0000 |
| SPI → UART | 0364 | 0002 | 0032 | 0042 | 00FA | 0001 |
| UART → I2C | 0364 | 0000 | 0032 | 0042 | 00FA | 0002 |
| I2C → UART | 0364 | 0000 | 0032 | 0042 | 00FA | 0003 |
| SPI → I2C | 0364 | 0001 | 0032 | 0042 | 00FA | 0004 |
| I2C → SPI | 0364 | 0003 | 0032 | 0042 | 00FA | 0005 |

Divider 868 gives approximately 115,207 UART baud. SPI divider 50 generates 1 MHz master SCLK. I2C divider 250 generates a nominal 100 kHz master SCL. SPI and I2C slave inputs follow an external source that must meet the bridge synchronizer timing contract. These are configuration examples for simulation or future board integration. See [measured protocol timing](../docs/protocol_performance_analysis.md).
