# Assertion negative controls

tb_completion_checker schedules synthetic requests and prior-edge engine done separately from controller completion. It tests legal early/exact results, minimum/default/intermediate dividers, SPI alignment, an I2C short address-NACK deadline, reset cancellation, and subsequent obligation isolation. Separate cases inject missing, one-cycle-late, wrong-owner, duplicate and overlapping completion behavior.

tb_invariant_checker supplies synthetic sampled state directly, including a legal FIFO operation and isolated multi-start, incorrect route, out-of-range count, invalid flags, occupancy error, rejected-write mutation, bad sticky clear, UART RX inconsistency, SPI alignment, I2C data phase after address NACK and an unknown control. Specific property IDs and exactly one relevant failure are required. No synthetic test changes or instruments the production RTL for structural coverage.

The runner rejects an unexpected failure even when XSim returns zero. Standalone synthetic log tests cover missing markers, wrong IDs, unexpected results, incomplete completion and unresolved or contradictory accounting. The original legacy negative control remains independent.
