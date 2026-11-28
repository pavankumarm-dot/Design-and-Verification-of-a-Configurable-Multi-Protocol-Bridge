# Maximum-frequency characterization

The slack-derived preliminary estimate is 1000 ÷ (10 − 3.118) = 145.31 MHz. It assumes the same path and a period-only change. Relative clock edges, uncertainty and reset checks can change independently. Fresh implementation can change placement, routing and cell choices.

| Experiment | Result |
| --- | --- |
| Fixed route, 145 MHz | +0.015 ns setup, +0.122 ns hold |
| Fixed route, 146 MHz | −0.033 ns setup, −0.165 ns TNS, five failing endpoints |
| Fresh 125 MHz implementation | +1.350 ns setup, +0.087 ns hold |
| Fresh 140 MHz implementation | +0.609 ns setup, +0.122 ns hold |
| Fresh 145 MHz implementation | +0.807 ns setup, +0.122 ns hold |
| Fresh 150 MHz implementation | +0.403 ns setup, +0.108 ns hold |

Vivado periods are recorded at picosecond resolution. Fresh experimental flows start with the production RTL and isolated single-clock constraints. The experimental flows use default synthesis, optimization, placement and routing. All four fresh implementations met the scoped internal gate, including downstream recovery/removal and pulse width. 150 MHz is the highest candidate tested in a fresh route. Physical maximum frequency is unavailable.

- [Fixed-route timing sweep](../reports/stage7/fixed_route_frequency_sweep.csv)
- [Fresh implementation results](../reports/stage7/frequency_implementation_results.csv)

![Fixed-route setup margin versus frequency](../reports/stage7/fixed_WNS.svg)
