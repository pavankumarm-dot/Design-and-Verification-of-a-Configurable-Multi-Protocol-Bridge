# Final engineering sign-off

The release target is the virtual `xc7a35tcpg236-1` at 100 MHz using the twelve frozen RTL modules. Consult the [machine-readable Stage 8 verdict](../reports/stage8/regression_verdict.json) and [engineering transcript](../reports/stage8/stage8_summary.txt) for the status of each gate.

The verification scope includes independent protocol scoreboards, mandatory functional-bin observations, enhanced assertion activation, bounded completion accounting, mapped CDC/reset checks, STA and pin-level RTL/netlist comparisons. SDF is a targeted simulation with min and max backannotation. The high-clock Stage 7 implementation remains experimental.

Release review includes the [requirements matrix](requirements_traceability_matrix.md), [historical audit](../reports/stage8/historical_artifact_integrity.txt), [frozen-source hashes](../reports/stage8/source_integrity.txt), [artifact manifest](../reports/stage8/artifact_manifest.csv), [known limitations](known_limitations.md) and [proposed release notes](release_notes.md).
