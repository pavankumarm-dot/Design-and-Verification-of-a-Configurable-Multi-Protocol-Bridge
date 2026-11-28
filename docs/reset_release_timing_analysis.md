# Reset release timing analysis

The preserved Stage 6 route reproduced three removal violations at 300 ns on I2C slave FDPEs. A release at 305 ns completed without timing diagnostics. Across 96 release offsets, 59 had violations and all reset configuration smokes completed. One of four additional pulse cases produced six further diagnostics. [Baseline sweep](../reports/stage6br/baseline_reset_phase_analysis.txt)

For Stage 6B-R, report external port fanout, the interstage clocked path and every downstream asynchronous clear or preset endpoint separately. The routed reports use setup and hold analysis for the interstage path and recovery and removal for the synchronized distribution. The virtual reference constraints leave external reset arrival asynchronous. Inspect the effective constraints and the slow and fast corner paths before accepting reset timing.
