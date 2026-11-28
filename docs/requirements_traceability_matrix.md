# Requirements traceability matrix

| ID | Module | Verification | Result | Qualification |
| --- | --- | --- | --- | --- |
| UART-01 | uart_tx / uart_rx | [unit, exhaustive and framing-error](../reports/stage8/rtl_gate.json) | PASS | External timing open |
| SPI-01 | spi_master / spi_slave | [unit, matrix and SPI partial-frame](../reports/stage8/rtl_gate.json) | PASS | Slave MISO fixed zero |
| SPI-02 | spi_master / spi_slave | [matrix and pin decoders](../reports/stage8/rtl_synth_routed_comparison.csv) | PASS | Electrical timing open |
| I2C-01 | i2c_master / i2c_slave | [matrix, errors and capacity tests](../reports/stage8/rtl_gate.json) | PASS | Write-byte path |
| I2C-02 | bridge_top / I2C engines | [resolved-bus protocol models](../reports/stage8/rtl_gate.json) | PASS | Board interface external |
| I2C-03 | bridge_top | [physical testing](../reports/stage8/../../docs/known_limitations.md) | BLOCKED | Pin and electrical qualification pending |
| BRG-01 | protocol_router | [integrated exhaustive and pin comparisons](../reports/stage8/rtl_synth_routed_comparison.csv) | PASS | Virtual scope |
| BRG-02 | bridge_top | [exhaustive integration](../reports/stage8/integrated_functional_bins.csv) | PASS | 1,536 conversions |
| FIFO-01 | fifo | [unit, burst and FIFO stress](../reports/stage8/rtl_gate.json) | PASS | First-word-fall-through |
| FIFO-02 | fifo / protocol_router | [FIFO stress and ordering](../reports/stage8/integrated_functional_bins.csv) | PASS | Ingress backpressure varies by protocol |
| CFG-01 | config_register | [unit, matrix and reset](../reports/stage8/rtl_gate.json) | PASS | Host quiet-window contract |
| CFG-02 | bridge_top / config_register | [arbitration, assertion and pin suites](../reports/stage8/rtl_gate.json) | PASS | Synchronized ingress detection |
| CFG-03 | protocol_router / bridge_controller | [mode tests and assertions](../reports/stage8/integrated_functional_bins.csv) | PASS | Virtual scope |
| CFG-04 | bridge_controller | [unit, directed and errors](../reports/stage8/rtl_gate.json) | PASS | Event has precedence |
| CFG-05 | config_register / fifo | [flush handoff, FIFO and directed](../reports/stage8/rtl_gate.json) | PASS | Active sink can continue |
| RST-01 | reset_synchronizer | [reset unit and routed SDF recovery](../reports/stage8/reset_unit_results.csv) | PASS | Physical pulse-width exposure remains |
| RST-02 | bridge_top | [20 reset integration scenarios](../reports/stage8/reset_integration_results.csv) | PASS | Virtual scope |
| CLK-01 | protocol engines | [maximum-divider RTL and pin suite](../reports/stage8/rtl_synth_routed_comparison.csv) | PASS | External maximum rates unqualified |
| CLK-02 | bridge_top | [routed STA and reset timing](../reports/stage8/reference_timing_summary.rpt) | PASS | External delays remain open |
| CDC-01 | bridge_top | [mapped structure, placement and connectivity](../reports/stage8/reference_synchronizers.csv) | PASS | Structural evidence only |
| CDC-02 | bridge_top | [physical interface qualification](../reports/stage8/../../docs/known_limitations.md) | BLOCKED | Board testing pending |
| FPGA-01 | bridge_top | [Vivado utilization and routing](../reports/stage8/reference_utilization.rpt) | PASS | Virtual part |
| PERF-01 | bridge_top | [Stage 7 pin latency and throughput](../reports/stage8/../stage7/protocol_performance_summary.txt) | PASS | Historical Stage 7 measurements |
| PWR-01 | bridge_top | [Stage 7 vectorless and SAIF](../reports/stage8/../stage7/activity_based_power_results.csv) | PASS | Probabilistic annotation remainder |
| COV-01 | bridge_top | [fresh observation recomputation](../reports/stage8/integrated_functional_bins.csv) | PASS | Functional observations only |
| COV-02 | bridge_top | [historical XSim/XCRG audit](../reports/stage8/../../docs/stage4c_verification_signoff.md) | BLOCKED | Historical tool-accounting anomaly |
| BOARD-01 | bridge_top | [physical integration](../reports/stage8/../../docs/known_limitations.md) | BLOCKED | Board DRCs and external I/O still open |

[CSV source](../reports/stage8/requirements_traceability.csv)
