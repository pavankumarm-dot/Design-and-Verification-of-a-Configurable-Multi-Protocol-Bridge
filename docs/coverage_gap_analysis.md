# Coverage gap analysis

Native reports are blocked by the installed xcrg license gate. The gap CSV documents source-based review candidates and whether they are exercised functionally, defensive, unused or outside scope. None are claimed as tool-reported uncovered items. The exclusions CSV contains no applied exclusions.

The targeted closure bench independently exercises UART false-start phase and duration, bad stops, adjacent frames and reset at three receive times. It also exercises all four SPI slave modes, partial transfers of lengths 1 through 7 with phase offsets, and valid recovery and reply. FIFO simultaneous boundaries, I2C capacity and both destination NACK paths, protected writes and sticky clear priority already have pin-level baseline evidence. The closure run writes a native database. The exact additional covered structural items and raw versus adjusted coverage are pending licensed reports.

Review any actual uncovered branch or condition by source identity before classifying it as a reachable gap, defensive path, unreachable by contract, constant/unused, unsupported feature, tool limitation or defect. Retain raw denominators and use exact exclusions only after evidence and review.
