# Assertion activation and vacuity

The assertion report separates evaluation from evidence that an obligation was created. RULE_REPORT records enabled clocks, meaningful guard hits, and failures. Clocked invariants such as known state are active whenever enabled. Event-dependent rules such as a rejected write, SPI frame end or an inactive I2C source gate have their own guards. Reset events are counted by the reset guard. Reported global enabled clocks count the active-reset-release clock domain, so they are not a reset duration measure.

The completion report distinguishes created, completed, reset-cancelled, expired and outstanding obligations. The runner rejects unresolved or inconsistent accounting. Native concurrent action blocks are distinct from procedural counters. The original cover-property action did not execute in the capability probe; native assertion coverage percentages are unavailable here. Synthetic fault results are separate from activity observed on the DUT.

The testbench stops only after its functional verdict. Final report blocks emit per-rule evidence and obligation counts at that stop. Use the CSV aggregate to identify zero hits by run and across all DUT runs. Groups can be legitimately inactive in a scenario that does not stimulate their antecedent.
