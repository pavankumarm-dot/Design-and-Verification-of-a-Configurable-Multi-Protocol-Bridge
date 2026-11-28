# Activity-based power analysis

XSim `open_saif`, `log_saif` and `close_saif` captured the routed functional netlist after reset, starting at 1 µs. The ten deterministic workloads use seed 1, six sustained routes, idle, mixed modes with legal configuration changes, a short burst and a minimum-divider high-activity case. Activity validation checks format, DUT hierarchy, clock transitions, duration and successful delivery counts. Vivado imports the matching routed hierarchy with `read_saif -strip_path tb_bridge_integrated/dut`.

The native capability probe found XSim's VCD logging commands and Vivado's read_vcd command. The characterized workload data uses SAIF.

The idle estimate is 0.070 W at Medium confidence and 727/944 net matches. Active points are 0.072–0.073 W at High tool confidence and 765/944 matched nets. Vivado applies probabilistic estimates to the other nets. Asynchronous behavior and delay-induced glitches can differ from functional-netlist activity. The estimates remain sensitive to tool defaults and physical I/O assumptions.

- [Activity scope and mapping](../reports/stage7/activity_annotation_inventory.csv)
- [Workload windows and settings](../reports/stage7/workload_inventory.csv)
- [Activity-based power table](../reports/stage7/activity_based_power_results.csv)

![On-chip power estimates by workload](../reports/stage7/workload_power.svg)
