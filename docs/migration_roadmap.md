# Vivado migration roadmap

```text
rtl/                          Protocol engines, bridge core and approved FPGA wrapper
verification/eda_playground/  Original Xcelium testbench and its simulator settings
verification/vivado/          XSim entry point and any simulator-specific support
scripts/                      Versioned CMD, PowerShell and Tcl entry points
constraints/                  Approved target and board constraints
docs/                         Architecture, compatibility and migration decisions
reports/                      Retained baseline and later sign-off reports
build/                        Reproducible simulator and implementation output
```

Stage 0 leaves all twelve original sources at repository root. Future moves should preserve the original EDA Playground include tree and be reviewable separately from behavioral edits.

After approval, confirm the MODE and ingress-lock contracts. Run focused RTL synthesis with an approved installed part and review reset inference, warnings, CDC and inferred FIFO resources. Resolve confirmed gaps individually with regression checks. Keep the original pin-level stimulus, monitor, scoreboard, directed tests and coverage definitions. Develop only the XSim adaptations demonstrated necessary by the compatibility evidence.

The installed catalog returned artix7, artix7l, aartix7 and qartix7. The conventional Artix-7 xc7a35tcpg236-1 is available and is the recommended provisional virtual build candidate if no development board is available. Other catalog examples are xc7a12ticsg325-1L, xc7a12tlcsg325-2L, xa7a35tcsg325-1I and xq7a50tfg484-1I. Device catalog presence establishes availability in the installation. Synthesis entitlement and fit have not been measured. For hardware, use the board's exact part, package, speed grade, oscillator, I/O voltage, pull-ups and pins from its documentation. No part, pin assignment or board clock is selected here.

Proceed to implementation only after synthesis and regression review. Derive timing constraints from the selected clock and external interface requirements. Review timing, utilization, CDC, DRC and I/O reports before physical tests.
