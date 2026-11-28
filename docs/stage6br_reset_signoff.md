# Stage 6B-R reset sign-off

**PASS for the virtual 100 MHz xc7a35tcpg236-1 implementation.** Vivado and XSim 2026.1, build 6511674, executed the baseline and corrected work. The clean checkout began on vivado-migration at 5b13547. The local origin/vivado-migration tracking reference also resolved to 5b13547. Local main and origin/main remain at 00fda40.

| Phase | Verdict | Measured result |
|---|---|---|
| 1. Original reset and timing | Pass | Three historical I2C slave release violations reproduced at 300 ns. None at 305 ns. |
| 2. Architecture | Pass | One new reset synchronizer and nine top-level reset reconnections. |
| 3. Independent reset verification | Pass | 507 unit checks and 1,440 full-bridge checks across 20 interruption scenarios. |
| 4. Historical RTL verification | Pass | All nine unit benches, 16 integration cases, legacy seeds and 49 enhanced cases. |
| 5. Synthesis | Pass | Two distinct FDCE synchronizer stages, 55 port bits and distributed RAM FIFO. |
| 6. Implementation | Pass | Default optimization, placement and routing. The final checkpoint reopened and 641 of 641 nets routed. |
| 7. Recovery and removal | Pass | 296 downstream pins analyzed, worst slack +4.965 ns recovery and +0.768 ns removal. |
| 8. Routed timing simulation | Pass with classified diagnostics | Zero downstream release violations. Eight first-stage release diagnostics and three assertion-edge model diagnostics retained. |
| 9. Three-way functional validation | Pass | 13 cases and 2,853 matching decoded records across all three designs and the preserved Stage 6 baseline. |
| 10. Final review | Pass in virtual scope | Historical evidence and original RTL preserved. Board and structural closure remain open. |

## Reset mechanism and measurements

The baseline distributed active-low external reset directly to 296 asynchronous pins, including 272 clear pins and 24 preset pins. The 300 ns release generated I2C slave removal diagnostics at sda_p_reg, scl_m_reg and scl_s_reg. The model timestamp separations were 114, 225 and 225 ps against limits of 358, 389 and 347 ps. The pin smoke completed readback at both original phases. The 96-offset baseline sweep found 138 release diagnostics across 59 offsets, affecting seven production modules. Four additional pulse cases produced three assertion diagnostics and three further release diagnostics. [Original inventory](../reports/stage6br/original_reset_inventory.csv) [Baseline reproduction](../reports/stage6br/reset_violation_reproduction.txt) [Sweep data](../reports/stage6br/baseline_reset_phase_sweep.csv)

Production changes are limited to the new reset_synchronizer.sv and bridge_top.sv. The latter instantiates the shared synchronizer and connects the final stage to the nine functional reset consumers. Reset is still asynchronously asserted with a stopped clock. RTL releases after two qualifying rising edges and functional state first samples on the following edge. SDF observation found final release at 320.059 ns and 319.617 ns at the max and min triplets for a 300 ns pin release. For the 305 ns stimulus those timestamps were 330.059 ns and 329.617 ns. Actual physical latency can vary near an edge. [Design and host contract](reset_synchronizer_architecture.md) [Mapped observations and model limits](../reports/stage6br/reset_timing_before_after.txt)

## RTL and assertion revalidation

The historical nine unit benches passed 3,537 checks. The 16 integrated cases passed 36,518 checks and delivered 3,472 bytes, including 1,536 exhaustive and 1,000 randomized conversions. All 1,731 required functional bins were freshly observed. Both legacy seeds passed with 133 comparisons each, comprising 108 generated transactions and 25 added expectations. The runs retained 58 directed checks, 108 legacy functional bins and meaningful activation of all 12 original assertions. The legacy negative control produced 134 expected failures on 134 start events.

All 28 enhanced rule IDs had nonzero activation. Of 3,757 completion obligations, 3,750 completed and seven were cancelled by reset. None expired or remained unresolved. The new full-bridge reset suite created 29 obligations, completed 20 and cancelled nine. It delivered one independently decoded byte after each of 20 reset interruptions on all six routes, with no unexpected or missing bytes. The standalone unit observed 45 assertions and 44 releases and rejected missing-assertion, early-release and unexpected-transition controls. Targeted UART RX, SPI slave and FIFO flush-handoff tests passed. [RTL gate](../reports/stage6br/rtl_gate.json) [Reset cases](../reports/stage6br/reset_integration_results.csv) [Assertions](../reports/stage6br/reset_assertion_results.csv)

## Physical implementation

Synthesis completed with one ordinary warning and no critical warnings or errors. The FIFO mapped to one RAM32M and two RAM32X1D primitives. Routed utilization was 344 LUTs, 298 flip-flops, six LUTRAM sites and one BUFG. There were zero latches, BRAM, DSP or SRL. The two added LUTs implement the two reset inversions. The two added flip-flops implement the release pipeline.

The routed timing summary reports +3.118 ns setup WNS and +0.122 ns hold WHS, with zero TNS, THS and failing endpoints among 487 analyzed internal endpoints. The historical comparison is +3.413 ns WNS and +0.094 ns WHS. External reset reaches two asynchronous clear pins only. The final stage drives 296 production endpoints. No timing exception was added. The reset synchronizer flops share SLICE_X5Y4 at AFF and A5FF. Their interstage setup and hold slack is +9.272 ns and +0.122 ns. The interstage fast-corner route delay is 56 ps. All seven original protocol pairs are preserved and colocated per pair. [Implementation](../reports/stage6br/synthesis_and_implementation.txt) [Timing](../reports/stage6br/timing_comparison.csv) [Reset STA](../reports/stage6br/reset_recovery_removal_analysis.txt) [Synchronizers](../reports/stage6br/synchronizer_inventory.csv)

## Backannotation and functional results

Both original corrected timing smokes completed without a diagnostic. Each corrected SDF triplet passed 96 release offsets, four repeat-pulse cases and an additional active UART-to-SPI interruption and recovery test. The phase runs produced six first-stage max-triplet and two first-stage min-triplet removal messages. The mapped probes that exercised local diagnostics showed staged release and no modeled X event. Generated XON settings and notifier behavior limit this observation. Three other diagnostics occurred on the downstream preset assertion edge. The log edge, pulse time and SDF entries identify a model edge mismatch on assertion. Their raw messages are retained separately from release checks. [SDF validation](../reports/stage6br/sdf_annotation_validation.txt) [Phase comparison](../reports/stage6br/reset_phase_comparison.csv) [Measured figure](../reports/stage6br/reset_phase_comparison.svg)

The three-way pin regression reproduced the historical 1,536 exhaustive and 600 deterministic randomized conversions per design. It passed maximum-divider transfers on all six routes. The independent transaction records, public status, ordering, randomized input, durations and timestamps matched the preserved Stage 6 results. Comparison was based on simulation records. Negative controls rejected invalid checkpoints, failed SDF annotation, malformed or missing records, payload mismatches, incomplete route status, downstream release violations and timeouts. [Pin comparison](../reports/stage6br/rtl_synth_routed_comparison.csv) [Controls](../reports/stage6br/runner_negative_controls.txt)

## Integrity, workflow and remaining decisions

All 12 original root SystemVerilog files, ten unaffected modular RTL files, the historical report trees, all 29 native coverage databases and the manifest-checked Stage 4B, 4C, 5 and 6 artifacts remain intact. Generated artifacts remain in the ignored build tree. No commit, push, bitstream, hardware programming or Stage 7 work occurred. Failed intermediate commands remain in the stage build tree. The place-report retry corrected Vivado's indexed flop-name lookup. The export retry preserved the synthesized netlist before writing the routed functional netlist. The pin wrapper retry corrected the run directory parsing and input report encoding. [Source integrity](../reports/stage6br/source_integrity.txt) [File inventory](../reports/stage6br/final_git_status.txt) [Artifact manifest](../reports/stage6br/artifact_manifest.csv) [Reproduction commands](reset_hardening_workflow.md)

Qualified structural coverage remains blocked under the existing Stage 4C XSim/XCRG accounting limitations. The historical structural evidence applies to the pre-correction RTL. External timing is missing for 28 inputs and 24 outputs. NSTD-1, UCIO-1 and CFGBVS-1 remain open, and external CDC and reset pulse-width assumptions still need physical validation. The corrected design is ready for Stage 7 virtual-baseline review. Physical deployment remains open. [DRC and CDC review](../reports/stage6br/drc_cdc_review.txt)
