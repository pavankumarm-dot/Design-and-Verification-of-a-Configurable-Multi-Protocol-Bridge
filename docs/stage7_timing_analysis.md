# Stage 7 static timing analysis

Vivado reported the worst setup path at the slow process corner from `u_cfg/baud_div_reg[1]/C` to `u_utx/shreg_reg[0]/CE`. Its 6.538 ns data delay includes 2.874 ns logic and 3.664 ns routing across nine logic levels. Skew is −0.104 ns and clock uncertainty is 0.035 ns. The worst hold path is the fast-corner interstage path between the two reset synchronizer registers, at +0.122 ns.

The single-clock timing summary contains 487 setup and hold endpoints and 311 pulse-width endpoints. Downstream reset recovery and removal were checked separately on 296 asynchronous pins. The reset source is asynchronous at its two external reset synchronizer endpoints. The 20 worst setup and hold samples are ranked selections.

- [Vivado reference timing summary](../reports/stage7/reference_timing_summary.rpt)
- [Setup path table](../reports/stage7/critical_setup_paths.csv)
- [Hold path table](../reports/stage7/critical_hold_paths.csv)
- [Reset endpoint timing](../reports/stage7/reference_downstream_reset_paths.csv)
- [Clock pulse-width checks](../reports/stage7/reference_pulse_width.rpt)
- [Unconstrained path inventory](../reports/stage7/reference_unconstrained_paths.txt)

![Worst setup and hold slack distribution](../reports/stage7/timing_slack_distribution.svg)

External timing constraints and physical interface assumptions are open.
