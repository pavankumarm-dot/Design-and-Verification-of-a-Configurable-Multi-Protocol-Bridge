# Configuration-aware completion deadline

Use E0, the rising edge sampling sink_start while the controller is in START, as the origin. The selected engine accepts start at E0. When an engine reaches its terminal branch after N system cycles, it sets its done register on that edge. At E(N+1), the controller samples engine done and registers xfer_done. The checker samples xfer_done at E(N+2). It checks the preceding engine-done vector against the destination captured at E0.

| Path | Engine duration N | Bound in checker samples |
|---|---|---|
| UART | 1 start, 8 data, 1 stop, each baud divider D | 10D + 2 |
| SPI | Setup D, sixteen edge intervals D, end hold D, optional polarity alignment A | 18D + A + 2 |
| I2C ACKed address, either data ACK or data NACK | START 4D + address 32D + address ACK 4D + data 32D + data ACK 4D + STOP 4D | 80D + 2 |
| I2C address NACK | START 4D + address 32D + address ACK 4D + STOP 4D | 44D + 2 |

A is one if the pre-start SCLK differs from CPOL, otherwise zero. CPHA changes sample/drive edges without changing the edge count. The independent I2C pin interval from START to STOP removes three quarters from request-to-done, so its ACKed duration is 77D and address-NACK duration is 41D. Capture both I2C bounds at start and select the short one once the transaction's synchronized address NACK is visible. The DUT clears the previous NACK on start, before the first pending cycle samples it. Source reception, FIFO queueing and pin-level end-to-end latency are outside the checker antecedent.

Arithmetic uses 64-bit unsigned cycles. Completion at the limit is allowed. At limit+1 a completion is late and absence is missing. An asynchronous reset cancels and clears the outstanding obligation; idle completion, overlapping start, and ownership mismatch are separately reported. There is no extra arbitrary timing margin.

The fixed-deadline demonstration uses a generated copy of the integrated scenario include with the maximum loop limited to mode 0. It reuses the existing legal UART-to-SPI request and independent pin oracle. In the observed run the unchanged A6 fired at clock 20,000, while the enhanced checker completed at clock 1,179,632 and byte 0xA0 was decoded successfully. Run all six enhanced maximum cases with -Suite maximum -TimeoutSeconds 600.
