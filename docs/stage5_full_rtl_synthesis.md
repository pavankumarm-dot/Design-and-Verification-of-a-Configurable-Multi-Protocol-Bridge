# Stage 5 full RTL synthesis

Vivado 2026.1 Build 6511674 synthesized the unchanged eleven-module production manifest as `bridge_top` for the Basys 3 reference part `xc7a35tcpg236-1`. Stage 5A reproduced the historical functional counts and freshly measured 1,731 mandatory bins. Vivado reopened the DCP and exported a functional netlist. The paired XSim comparison passed all required conversions and boundary trials. The Stage 4 structural coverage accounting issue remains **OPEN**. [Summary](../reports/stage5/stage5_summary.txt)
