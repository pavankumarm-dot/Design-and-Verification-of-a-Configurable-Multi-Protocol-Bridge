# Reset verification plan

The standalone monitor counts rising edges after external release. It tests stopped and restarted clocks, asynchronous assertion, release near either side of a clock edge, held reset and cancellation by reassertion. Testbench-only missing-assertion, premature-release and unexpected-transition controls exercise the checks.

The integrated reset suite independently drives and decodes UART, SPI and I2C pins. Internal state observations confirm that each intended interruption point is reached. Checks sample FIFO pointers, configuration, sticky flags, quiet outputs and cancellation before decoding a recovery byte. The historical pin-only decoder still uses a five-edge initialization wait and scoreboard cancellation follows external assertion. Enhanced assertions and RTL instrumentation use effective production reset.

The historical unit, integrated, legacy and enhanced suites retain their configuration-aware deadlines and their original coverage requirements. The functional netlist suite replays all 13 historical pin cases against each of the three designs.
