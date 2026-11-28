# Requirements specification

The verified scope is a virtual FPGA implementation with sampled serial inputs and a 100 MHz reference.

- **UART-01** 8N1 TX and RX framing with programmable baud.
- **SPI-01** Master transmits and slave receives framed bytes.
- **SPI-02** Support all four CPOL/CPHA settings.
- **I2C-01** Match seven-bit write address and handle address/data ACK and NACK.
- **I2C-02** Drive low and release SDA/SCL through open-drain controls.
- **I2C-03** Physical pull-ups and electrical behavior.
- **BRG-01** Select all six conversion routes.
- **BRG-02** Deliver all 256 byte values on each route.
- **FIFO-01** Maintain arrival order and eight-entry capacity.
- **FIFO-02** Drop excess UART/SPI bytes or NACK I2C capacity.
- **CFG-01** Expose documented defaults and programming semantics.
- **CFG-02** Lock writes to addresses 0–5 during activity.
- **CFG-03** Reject routing in modes 6 and 7.
- **CFG-04** Preserve sticky bits and allow clear with event priority.
- **CFG-05** Flush queues on CTRL or accepted mode write.
- **RST-01** Assert asynchronously and release through two clock stages.
- **RST-02** Recover after interrupted traffic.
- **CLK-01** Operate with every supported divider including 65535.
- **CLK-02** Meet applicable 10 ns internal reference timing.
- **CDC-01** Preserve seven protocol pairs plus reset pair.
- **CDC-02** Qualify external CDC and reset timing.
- **FPGA-01** Implement resource footprint and complete route.
- **PERF-01** Characterize all six routes at 100 MHz.
- **PWR-01** Estimate power under defined activity and thermal assumptions.
- **COV-01** Observe all mandatory functional bins.
- **COV-02** Qualify structural statement/branch/condition/toggle coverage.
- **BOARD-01** Qualify board I/O, resource electrical timing and physical Fmax.

[Verification matrix](requirements_traceability_matrix.md)
