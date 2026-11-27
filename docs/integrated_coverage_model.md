# Stage 3 scenario coverage

The model is independent of the original 108 covergroup bins. A pin-validated output sets one of the 256 bits for its route. Exhaustive coverage has six route bins and 1,536 distinct route/byte bins.

The matrix defines 16 SPI bins (four settings on four applicable routes), 20 I2C bins (five addresses on four routes), and 24 route/settings-category bins (minimum, default, intermediate and maximum on six routes). Baud applies when UART is present, the SPI divider applies to the master and the I2C divider applies to the master. External clock periods are independently selected for slave paths.

The ordered valid transition grid has 30 bins, and transitions involving invalid modes have 26 bins. FIFO has nine occupancy bins and the suite separately checks simultaneous read/write at partial occupancy and at full. The burst plan has 42 route/length bins. Directed scenario bins cover configuration acceptance and rejection, UART framing error, address/data NACK, I2C capacity rejection, SPI partial lengths 1?7, ingress/buffering/egress reset, and recovery. Raw evidence for these case bins comes from passing scenario-specific checks and driver records.

The phase experiment is characterization only. Self-transitions are excluded from the distinct valid-transition cross and exercised separately as writes. Reserved I2C addresses, read and multi-byte master transactions, and arbitrary feature cross-products are excluded because the defined contract uses single-byte writes and a bounded interoperability matrix. Physical timing, metastability and RTL statement/branch/toggle coverage are separate.

See the machine-readable coverage report for defined, hit, uncovered and excluded groups.
