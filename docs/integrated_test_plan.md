# Integrated test plan

| Scenario | Stimulus and limits |
|---|---|
| Smoke and exhaustive | Two or 256 bytes per route. UART divider 16, SPI divider 8, I2C divider 8, SPI mode 0, address 42 hex. External SPI half period and I2C quarter period 60 ns. Complete drain between bytes. |
| Matrix | Eight payload rows per route. Rates 4/16/31 for UART, 4/8/13 for SPI, 4/8/19 for I2C. Rows cycle four SPI settings and I2C addresses 08, 21, 42, 55 and 77 hex. External half or quarter periods 45?66 ns. This is a bounded row set. |
| Burst | 1, 2, 4, 8, 9, 16 and 32 frames on each route. Increasing, decreasing, alternating, repeated and xorshift payloads. External SPI half periods 90 ns to UART and 360 ns to I2C, with 75 ns I2C quarters. UART-to-I2C runs baud divider 80. Guards alternate 1 and 31 ns in addition to protocol guard intervals. |
| FIFO | Two 12-frame overloads per conversion route. Predict nine admitted, three rejected, preserve ordered output and prove recovery. Check partial/full simultaneous boundary using pin-timed UART inputs, flush while a byte is in flight, and sample STATUS occupancy. |
| Modes | All 30 directed valid changes and 26 directed changes involving invalid modes. Test idle rewrite, suppressed output, invalid-mode address NACK and recovery. |
| Arbitration | Selected UART start/data/stop, selected SPI CS/active/final edge, I2C start/address/ACK/data/STOP, RX handoff, START/WAIT and completion. FIFO test supplies full rejection evidence. Compare safe idle and unselected activity. Characterize an external start 3 ns before a synchronous write edge while it remains unseen by the synchronizer. |
| Errors | False UART start and bad stop, simultaneous CTRL clear and new framing error, address/data NACK and subsequent ACK, I2C ingress mismatch/read rejection, SPI partial lengths 1?7, divider values 0?3 and STATUS writes. |
| Reset | Defaults, all three ingress engines, RX handoff, controller START, partial/full FIFO, active output on all three protocols and sticky errors. External models are released with reset. I2C line release is not assumed to produce a compliant STOP. |
| Maximum | One conversion per route. Set 65,535 for applicable destination and UART ingress. External SPI and I2C timing stays at 60 ns. Separate deadline and disabled waveform capture. |
| Random | Seeds 1, 7, 42, 123 and 2026. Reproducible xorshift generates groups of 1?4, payload/configuration variation, pin phase, half/quarter period and gaps. Each group drains before reconfiguration. |
| Performance | One isolated sample per minimum, default and intermediate configuration per route, one maximum sample per route, then 32-frame lossless bursts and separate controlled overload windows. |

Configuration tests cover each requested setting in the applicable routes. They do not form a Cartesian product. Maximum runs do not reuse the legacy fixed completion deadline. Physical metastability, electrical limits, multi-byte transactions, repeated START, clock stretching and multi-drop SPI are outside these simulation claims.

