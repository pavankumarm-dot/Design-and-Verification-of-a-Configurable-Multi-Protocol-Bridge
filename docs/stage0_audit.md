# Stage 0 RTL audit

Baseline: vivado-migration at 00fda40e2ed46513d2e6a24807742ac4578cd5f4. The repository contains twelve original SystemVerilog files. design.sv contains eleven RTL modules. The other files form the verification harness.

## Complete RTL hierarchy

All ten children are leaves defined in design.sv. The testbench separately instantiates another i2c_slave as the bus A target and bridge_sva as its checker.

```text
bridge_top
  u_cfg   config_register
  u_fifo  fifo (WIDTH=8, AW=3)
  u_rt    protocol_router
  u_ctl   bridge_controller
  u_urx   uart_rx
  u_utx   uart_tx
  u_ss    spi_slave
  u_sm    spi_master
  u_im    i2c_master
  u_is    i2c_slave
```

## Interfaces and dependencies

| Module | Inputs | Outputs |
|---|---|---|
| bridge_top | clk, rst_n, cfg_we, cfg_addr[2:0], cfg_wdata[15:0], uart_rxd, spi_s_sclk, spi_s_mosi, spi_s_cs_n, spi_m_miso, i2c_m_sda_i, i2c_s_scl_i, i2c_s_sda_i | cfg_rdata[15:0], uart_txd, spi_s_miso, spi_m_sclk, spi_m_mosi, spi_m_cs_n, i2c_m_scl_o, i2c_m_sda_o, i2c_s_sda_o, busy |
| uart_tx | clk, rst_n, baud_div[15:0], tx_start, tx_data[7:0] | tx, busy, tx_done |
| uart_rx | clk, rst_n, baud_div[15:0], rx | rx_data[7:0], rx_valid, frame_err |
| spi_master | clk, rst_n, clk_div[15:0], cpol, cpha, start, tx_data[7:0], miso | sclk, mosi, cs_n, rx_data[7:0], busy, done |
| spi_slave | clk, rst_n, cpol, cpha, sclk, mosi, cs_n, tx_data[7:0] | miso, rx_data[7:0], rx_valid, abort |
| i2c_master | clk, rst_n, clk_div[15:0], start, addr[6:0], wdata[7:0], sda_i | scl_o, sda_o, busy, done, nack_addr, nack_data |
| i2c_slave | clk, rst_n, own_addr[6:0], rx_ready, scl_i, sda_i | sda_o, rx_data[7:0], rx_valid, addr_hit, nack_sent, busy |
| fifo | clk, rst_n, flush, wr_en, wr_data[WIDTH-1:0], rd_en | rd_data[WIDTH-1:0], full, empty, count[AW:0], overflow, underflow |
| config_register | clk, rst_n, cfg_we, cfg_addr[2:0], cfg_wdata[15:0], lock, status_in[15:0] | cfg_rdata[15:0], mode[2:0], baud_div[15:0], cpol, cpha, spi_clk_div[15:0], i2c_addr[6:0], i2c_clk_div[15:0], mode_wr, mode_err, cfg_rej, clr_status, fifo_flush |
| protocol_router | mode[2:0], uart_rx_valid, uart_rx_data[7:0], uart_rx_err, spi_rx_valid, spi_rx_data[7:0], i2c_rx_valid, i2c_rx_data[7:0], fifo_full, sink_start, uart_busy, spi_busy, i2c_busy, uart_done, spi_done, i2c_done, i2c_nack | src_valid, src_data[7:0], src_err, rej_activity, i2c_rx_ready, uart_start, spi_start, i2c_start, sink_busy, sink_done, sink_nack, mode_valid, src_sel[1:0], sink_sel[1:0] |
| bridge_controller | clk, rst_n, mode_valid, fifo_empty, fifo_full, fifo_count[3:0], fifo_rd_data[7:0], cfg_we, flush, mode_err, rej_activity, cfg_rej, fifo_ovf, src_err, clr_status, sink_busy, sink_done, sink_nack | fifo_rd, sink_start, tx_data[7:0], busy, xfer_done, status[15:0] |

All sequential logic runs on rising clk. State, pointers and protocol registers use active-low asynchronous reset. FIFO data storage is clocked without reset and read asynchronously. SPI SCLK and I2C SCL are output waveforms or sampled inputs. They do not clock RTL registers.

## Protocols and transfer flow

- UART TX shifts LSB-first with start, eight data bits and stop. RX passes RXD through two flip-flops, qualifies the start at half a bit, then samples data and stop once per bit. Invalid stop produces frame_err and no rx_valid.
- SPI master latches CPOL/CPHA, holds CS around sixteen half-period edges and transmits MSB-first. CPHA selects which edge samples and which shifts. It captures MISO directly at its local sample event, and the resulting byte is unused by bridge_top. The SPI slave oversamples SCLK, CS and MOSI through independent two-flop chains, detects edges, and pulses rx_valid each complete byte. Partial-CS abort is wired internally but unused. MISO is driven and the bridge reply is fixed at 00.
- I2C master emits START, address+W, address ACK, one data byte, data ACK and STOP using four quarter-periods per SCL bit. Address NACK skips the data byte. SDA readback passes through two flops. The master has no SCL readback or stretching. The slave synchronizes SCL/SDA independently, detects START/STOP on SDA transitions with SCL high, accepts matching seven-bit write addresses and ACKs data when ready. Its state machine returns to data reception after an ACK and can accept successive bytes before STOP. Generated master transactions and original directed traffic use single-byte writes.
- The router selects UART to SPI (0), SPI to UART (1), UART to I2C (2), I2C to UART (3), SPI to I2C (4), or I2C to SPI (5). The selected RX pushes data on a valid pulse. I2C data ACK is conditional on FIFO space. UART and SPI have no backpressure and full writes are dropped. The I2C slave pad release is forced when I2C is inactive.
- The 8x8 first-word-fall-through FIFO uses four-bit wrap pointers. Count is modular write-minus-read, full is count bit 3, and empty is pointer equality. The lower three bits address storage. A full write is rejected even with a simultaneous read, and an empty read is rejected even with a simultaneous write. Flush resets pointers and overrides both operations. Underflow is visible to SVA and has no sticky status bit.
- Controller IDLE pops and latches the FIFO head only for a valid mode, available data, idle sink and no config write or flush. START pulses the routed sink start for one clock. WAIT exits on selected sink done and records NACK if present. Controller busy spans START and WAIT. Sticky events take priority over software clear.

## Register map

| Address | Register | Reset | Behavior |
|---|---|---|---|
| 0 | MODE | 0 | Bits 2:0. Any unlocked write flushes FIFO. Values 6 and 7 are stored, set err_mode and disable transfers. The historical directed tests expect this behavior. |
| 1 | BAUD_DIV | 16 | System clocks per UART bit, minimum 4 |
| 2 | SPI_CFG | 0 | Bit 0 CPOL, bit 1 CPHA |
| 3 | SPI_CLK_DIV | 8 | System clocks per SPI master half-period, minimum 4 |
| 4 | I2C_ADDR | 0x42 | Bits 6:0, common master destination and slave own address |
| 5 | I2C_CLK_DIV | 8 | System clocks per I2C master quarter-period, minimum 4 |
| 6 | CTRL | reads 0 | Bit 0 clears sticky flags; bit 1 flushes FIFO |
| 7 | STATUS | 0x0002 | Read-only. Bits 0 busy, 1 empty, 2 full, 3 mode, 4 config reject, 5 overflow, 6 master NACK, 7 UART framing, 11:8 count, 15:12 zero |

Addresses 0–5 lock only while the controller is busy. Divider values below four, locked writes and writes to STATUS raise cfg_rej. MODE writes with 6/7 have separate mode_err semantics. Idle invalid-mode RX activity can also set mode error. Inactive I2C address ACK is suppressed at the top-level pad control.

## Synthesis readiness

### Confirmed defects and specification gaps

- Configuration can change during ingress. The lock uses only c_busy and ignores an active UART/SPI/I2C receive and an idle interval with queued data. A divider write can change an in-progress UART RX bit count. A MODE write can flush pending bytes, and simultaneous ingress valid is discarded by flush. The original lock test covers the outgoing transfer only.
- If “reject invalid mode” means keep the previous valid MODE, the implementation and the existing directed tests implement a different contract. Agree whether to retain disabled-mode readback or reject the write before revising the design.
- The fixed 20,000-cycle SVA completion bound is shorter than a legitimate UART transfer at baud_div=65535 (655,350 bit cycles). This is a verification-contract defect for the full legal register range.
- Generator randomization failure is logged and generation continues. The testbench and watchdog print failure and call finish, which permits a zero process exit. Regression automation must evaluate the actual verdict.

### Potential design risks

- SPI slave and I2C slave use independently synchronized pins. External setup/hold, CS-to-first/last-edge offsets, duty cycle, pulse widths and minimum oversampling margins must be specified and tested. Closely spaced edges can arrive in a different order. UART uses a single center sample and needs realistic baud mismatch, jitter and minimum-divider testing.
- The controller has no timeout. A lost sink_done would leave it in WAIT. Current internal engines are finite under a running clock and stable configuration. SPI slave abort and I2C target NACK are not directly mapped into sticky status.
- Shared or multi-drop SPI requires a deliberate MISO release strategy. The current output drives zero out of selection.
- The verification I2C target is the same RTL slave, which can mask shared assumptions despite independent pin-level decoding in the monitor.

### FPGA-specific concerns

- SPI master reset assigns the dynamic input cpol to sclk in an asynchronous reset branch. A flip-flop's asynchronous preset/reset cannot directly load a variable. Inspect Vivado inference and use a constant reset value with idle-polarity handling if required.
- Synchronize external reset deassertion and review reset recovery/removal. Synchronizer stages have no ASYNC_REG attributes. Verify CDC reports and placement, preserving the relationship between synchronized signals.
- Constrain master MISO as a timed return path relative to generated SCLK if retained. At bridge_top, unused MISO receive data may be optimized away. Treat cfg inputs as synchronous to clk or provide a deliberate host CDC bridge.
- Open drain is represented by release enables, with no RTL internal tri-state. A board wrapper must drive only zero or high impedance at the pads, typically IOBUF for SDA and an open-drain SCL output. Use pull-ups and appropriate voltage banks and check rise times. Testbench tri1 nets are simulation models.
- FIFO has an asynchronous read, so expect registers or distributed memory. Uninitialized storage is gated by empty at the controller read and does not require a memory initialization file.

### Unverified assumptions

Static inspection found no RTL procedural delays, explicit initial blocks, obvious latch paths, combinational loops or multiple procedural drivers. Combinational decodes supply defaults or complete cases. Intentional arithmetic is bounded: 16-bit counters and divider-minus-one, three-bit UART/I2C data indexes, four-bit SPI edge counter, two-bit I2C quarter phase and four-bit FIFO pointers. Standalone modules assume legal divisors supplied by config_register. Synthesis diagnostics, mapping, timing, DRC and CDC results remain open. No FPGA implementation or hardware testing was performed.
