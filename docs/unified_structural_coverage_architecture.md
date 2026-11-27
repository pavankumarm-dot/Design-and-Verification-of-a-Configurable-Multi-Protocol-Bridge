# Unified structural coverage architecture

The Stage 4C diagnostic harness reuses `tb_bridge_integrated` under the `STAGE4C_UNIFIED` compile define. One `tb_bridge_integrated.dut` persists across sixteen scenarios. The original one-case entry point uses the same scenario task. The [scenario map](../reports/stage4c/scenario_mapping.csv) records reuse and deferred adaptations.

The existing pin drivers and ordered scoreboard exercise UART, SPI and resolved open-drain I2C. Each case resets the bridge and per-case observation state. The simulator accumulates structural coverage across these resets. Assertion and completion counters remain live across cases. The simulation emits an ordered begin/result pair for each case, a global verdict and final assertion accounting. Scenario and global watchdogs bound simulation time.

XCRG's module inventory resolves each production source to its named DUT instance. The parser reads the explicit instance tables for eleven modules and validates their counts. Coverage of the harness and bound assertion modules is outside that scope. The integrated model uses pin-level I2C behavior without a separately instantiated reference peripheral.

The native same-snapshot merge experiment generated copied hierarchies. A single continuous run avoids that behavior. The independent statement attribution discrepancy still blocks exact statement sign-off. See the [strategy decision](../reports/stage4c/coverage_strategy_decision.txt).
