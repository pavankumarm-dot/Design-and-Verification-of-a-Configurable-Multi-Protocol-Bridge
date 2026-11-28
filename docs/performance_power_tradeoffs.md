# Performance and power trade-offs

The like-for-like eight-byte UART-to-SPI fixed-divider profile delivered 560.0 kB/s with a mean pin latency of 3.015 µs at 100 MHz. At 150 MHz it delivered 839.5 kB/s with a mean pin latency of 2.010 µs. Divider-adjusted profiles round each clock-derived divider to the nearest legal integer and preserve approximately comparable external rates. The high-frequency test uses Vivado's 6.667 ns reported period.

The vectorless total increases from 0.080 W to 0.085 W with Low confidence. Activity-based energy per delivered byte uses aligned workload windows at 100 MHz. For the sustained UART-to-SPI workload, the derived total and dynamic estimates are about 121 nJ and 3.3 nJ per delivered byte. The vectorless comparison carries separate assumptions and supplies no higher-frequency workload energy result.

Retain 100 MHz as the official reference. It has higher setup and reset recovery margins, the complete pin regression and quantified workload activity. Deployment still requires physical I/O, external timing, clock-domain and reset qualification.

- [Operating-point comparison](../reports/stage7/performance_power_tradeoff.csv)
- [Activity-derived energy estimates](../reports/stage7/energy_per_byte_estimates.csv)
