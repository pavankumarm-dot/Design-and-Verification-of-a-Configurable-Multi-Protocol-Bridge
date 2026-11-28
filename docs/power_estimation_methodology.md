# Vectorless power estimation

Vivado `report_power` ran on the 100 MHz routed reference and on four fresh implementations. The reference estimate is 0.080 W total, 0.070 W static and 0.010 W dynamic, at Low confidence. The 150 MHz estimate is 0.085 W total and 0.015 W dynamic at Low confidence. Reported categories are rounded in watts.

The selected Vivado process model is typical at the commercial grade. Tool defaults include 25 °C ambient, 250 LFM airflow, a medium profile heat sink, a 12–15 layer medium board thermal model and effective 5 °C/W thermal resistance. Default unspecified primary inputs show 0.5 static probability and 12.5 million transitions/s at 100 MHz. Propagation yields differing estimates for internal signals. Voltage assumptions appear in the native supply table.

Physical pin standards and output loads are open. Vivado includes I/O in the on-chip total under its tool assumptions, which leaves that component unsuitable for board power characterization.

- [Reference native power report](../reports/stage7/vectorless_power_reference.rpt)
- [Vivado switching activity](../reports/stage7/vectorless_reference_switching_activity.rpt)
- [Vectorless frequency comparisons](../reports/stage7/vectorless_power_results.csv)
