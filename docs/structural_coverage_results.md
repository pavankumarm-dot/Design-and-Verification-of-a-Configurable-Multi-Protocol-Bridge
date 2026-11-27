# Structural coverage results

Vivado XSim instrumented statement execution, branch outcomes, condition outcomes and directional bit toggles using `-cc_type sbct`. Independent expression and FSM state or transition metrics were not advertised in the installed help or observed in the recovered reports.

The primary readable projection uses the 16 integrated snapshots and one source summary per production RTL file. The independent target model and verification sources are outside scope. The values describe bins exposed by XCRG. A blank metric is unavailable and is omitted from its summed denominator. The raw projection is 447/453 statements (98.68%), 366/382 branches (95.81%), 162/164 conditions (98.78%) and 778/1122 directional toggle bins (69.34%). The approximate toggle shortfall is 20.66 percentage points against the 90% goal for this projection. No exclusions were applied.

The integrated instance HTML contains native `_mcopy` entries. Treat the source summary as a tool-reported projection with all eleven RTL files represented. A unified union for the 28 baseline snapshots is unavailable. The legacy file report for UART TX gives 4,294,966,994 covered statements against 285 total. The strict parser rejects this result and the diagnostic output retains the failed metric as unavailable. Neither simulator-wide percentages nor instance-copy totals are used.

The [per-module breakdown](../reports/stage4b/module_coverage_breakdown.csv) contains individual and grouped counts. [Before/after diagnostics](../reports/stage4b/module_coverage_before_after.csv) retain the tool-reported projections without inferring newly covered items where identities are ambiguous. [Integrated chart](../reports/stage4b/integrated_coverage.svg).
