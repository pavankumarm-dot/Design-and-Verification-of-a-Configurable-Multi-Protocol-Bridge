# Production architecture

![Production bridge](figures/bridge_architecture.svg)

| Module | Instance | Responsibility |
| --- | --- | --- |
| bridge_top | root | Pin wiring and ingress-aware configuration lock |
| reset_synchronizer | u_reset | Shared two-register reset release |
| config_register | u_cfg | Host registers, command and rejection pulses |
| fifo | u_fifo | Eight 8-bit entries with first-word-fall-through |
| protocol_router | u_rt | Ingress mux, sink start selection and sink status mux |
| bridge_controller | u_ctl | Dispatch, completion and sticky status |
| uart_rx | u_urx | Synchronized UART 8N1 reception |
| uart_tx | u_utx | UART 8N1 transmission |
| spi_slave | u_ss | External SPI clock, select and MOSI reception |
| spi_master | u_sm | Clock, chip select and data launch |
| i2c_slave | u_is | SCL/SDA sampling, address matching and ACK |
| i2c_master | u_im | START, address, byte, ACK sampling and STOP |

Ingress data and valid select through `u_rt` to `u_fifo`. The controller asserts `fifo_rd`, captures `fifo_rdata` into `tx_data`, and sends that value to all sink data inputs. `u_rt` enables only the selected sink and returns `sink_busy`, `sink_done` and `sink_nack`. Configuration feeds the protocol engines and router, and controller status feeds register readback.

```mermaid
stateDiagram-v2
    [*] --> C_IDLE
    C_IDLE --> C_START: go, capture fifo_rd_data
    C_START --> C_WAIT: sink_start
    C_WAIT --> C_IDLE: sink_done, xfer_done
```

`go` requires a valid mode, data in the FIFO, an idle sink, no config write and no flush. Global active-low reset returns the controller to `C_IDLE`. The FIFO retains order through pointer-based enqueue and dequeue. Flush resets both pointers.

![Protocol data flow](figures/protocol_dataflow.svg)

The protocol CDC pairs synchronize UART RX, SPI slave SCLK/CS/MOSI, I2C master SDA and I2C slave SCL/SDA. The external serial clocks are sampled in the FPGA `clk` domain. The eighth pair synchronizes release of `rst_n`. Physical CDC and pulse-width qualification remains open.

![Reset and CDC](figures/reset_cdc_architecture.svg)
