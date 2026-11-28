# Stage 7 FPGA characterization

Vivado and XSim 2026.1 Build 6511674 characterized the committed Stage 6B-R production design at `02d36cc8453cfc75adf0ab21d4f61b023c61a873` on `vivado-migration`. The original corrected routed checkpoint was reopened for the Artix-7 `xc7a35tcpg236-1`. The official virtual reference remains 100 MHz.

| Result | Evidence |
| --- | --- |
| 100 MHz reference | +3.118 ns setup, +0.122 ns hold, +4.965 ns reset recovery, +0.768 ns reset removal |
| Original fixed route | Passed 145 MHz and failed setup at 146 MHz |
| Highest tested fresh implementation | 150 MHz with +0.403 ns setup and +0.108 ns hold |
| Reference verification | 2,853 matching pin records across corrected RTL, synthesized and routed designs |
| Reference utilization | 344 LUTs, 298 flip-flops, 641 completely routed nets |
| Activity import | 727/944 idle nets and 765/944 active nets matched |

See the [engineering sign-off](stage7_performance_signoff.md), [reproduction workflow](stage7_characterization_workflow.md) and [machine-readable verdict](../reports/stage7/regression_verdict.json).
