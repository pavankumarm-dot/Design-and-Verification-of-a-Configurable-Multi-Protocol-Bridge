# Preliminary timing analysis

The reference clock on `clk` is 100 MHz. Synthesized setup WNS is +4.079 ns with zero TNS. Hold WHS is +0.045 ns with zero THS. The analyzed model contains 486 timed endpoints, and the narrow hold margin is on a synchronizer path. There are 28 input and 24 output port bits without delays. The host timing contract, asynchronous interface assumptions, board I/O and reset release remain open for implementation. [Timing results](../reports/stage5/preliminary_timing_analysis.txt)
