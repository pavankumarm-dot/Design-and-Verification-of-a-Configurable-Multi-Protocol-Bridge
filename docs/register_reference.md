# Register reference

The host presents address, data and write enable before a rising edge of `clk`. Reads are combinational. Use one write edge per operation. These fields come from [config_register](../rtl/config_register.sv) and [bridge_controller](../rtl/bridge_controller.sv).

| Address | Name | Reset/read value | Access and field |
| --- | --- | --- | --- |
| 0 | MODE | 0x0000 | RW [2:0]. Every accepted MODE write flushes the FIFO. |
| 1 | BAUD_DIV | 0x0010 | RW [15:0], 4–65535 |
| 2 | SPI_CFG | 0x0000 | RW [1] CPHA, [0] CPOL |
| 3 | SPI_CLK_DIV | 0x0008 | RW [15:0], 4–65535 |
| 4 | I2C_ADDR | 0x0042 | RW [6:0], shared address for master destination and slave matching |
| 5 | I2C_CLK_DIV | 0x0008 | RW [15:0], 4–65535 |
| 6 | CTRL | always reads 0x0000 | Write pulse [0] clear sticky status, [1] flush queue |
| 7 | STATUS | 0x0002 | Read-only. Writes report configuration rejection. |

Reserved write bits are ignored and read as zero. The divider range applies to all three divider registers. Out-of-range writes preserve the previous value and set configuration rejection. Addresses 0–5 lock during selected ingress activity or handoff, nonempty FIFO, controller busy or selected sink busy. CTRL remains available. Hold sources quiet around host configuration writes to account for synchronized ingress detection.

| STATUS bits | Meaning |
| --- | --- |
| 0 | Controller busy |
| 1 | FIFO empty |
| 2 | FIFO full |
| 3 | Invalid mode or rejected nonselected activity, sticky |
| 4 | Rejected configuration write, sticky |
| 5 | FIFO overflow, sticky |
| 6 | I2C destination NACK, sticky |
| 7 | Source framing error, sticky |
| 11:8 | FIFO occupancy |
| 15:12 | Reserved, zero |

New error events take priority over a simultaneous clear. Flush takes priority over FIFO insertion and removal. An already-dispatched transfer can continue across a CTRL flush.
