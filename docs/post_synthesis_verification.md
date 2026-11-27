# Post-synthesis functional verification

The pin-only profile shares external drivers, decoders and the ordered scoreboard. RTL and synthesized netlist compile into separate snapshots. The netlist uses the installed UNISIM libraries and `glbl`. Both wait through the default GSR pulse before port reset and use the existing independent, resolved open-drain I2C model.

The profile converts lock and reset scheduling to pin events, public `busy`, status and readback. Exact original internal timing trials run in Stage 5A. Each representation passed 1,536 exhaustive conversions, 600 random conversions, and all six maximum-divider cases. [Functional summary](../reports/stage5/post_synthesis_summary.txt) [Comparison](../reports/stage5/rtl_netlist_comparison.csv)
