# Design issue register

The entries below record Stage 1 findings. The Stage 2 update at the end summarizes the implemented corrections.

## A. Configuration locking during ingress

bridge_top connects u_cfg.lock to c_busy, which is true when the controller is in START or WAIT. Registers 0 through 5 reject writes only with that lock, subject to independent divider validation. UART RX has an internal state but exposes no busy port. SPI slave exposes no busy port and internally uses synchronized CS. I2C slave already exposes busy, which is wired as i2c_s_busy but unused by the lock. It stays busy in IGN until a new START or STOP. A UART divider change can alter an active RX sampling window. SPI CPOL/CPHA affect live slave edge decode. I2C_ADDR affects address compare. MODE changes live routing and the I2C pad gate. The other dividers affect the selected egress. Every accepted MODE write flushes the FIFO, which wins over coincident input. During controller IDLE with queued bytes, cfg_we also blocks a pop. Existing sc_lock checks MODE and SPI_CFG writes during a slow outgoing SPI transfer; sc_invalid checks stored invalid mode readback and disabled routing.

Proposed contract: reject writes to addresses 0 through 5 during active selected ingress, any valid-byte handoff, nonempty FIFO, or active egress. Keep existing err_cfg semantics; keep CTRL clear and explicit flush behavior pending software review. Gate ingress busy by selected valid protocol. Export UART activity and start recognition, export SPI synchronized selection, and use I2C busy with qualified START detection. Include the first locally visible start event and final valid pulse in the lock. Define a host quiet interval covering the synchronizer latency for simultaneous external start and configuration writes. Decide explicitly whether an unaddressed I2C transaction holds the lock until STOP.

Directed plan: write BAUD during UART start/data, SPI_CFG during selected CS, I2C_ADDR between START and address decode, and MODE during a FIFO-nonempty idle handoff. Check current accepted readback and, where applicable, lost or misrouted bytes. Add clock-aligned writes at detected START and rx_valid, verify rejected writes and preserved bytes after a correction, and verify normal writes after drain. Exercise unrelated inactive pins, explicit flush, reset and invalid-mode recovery.

## B. SPI asynchronous reset

spi_master assigns sclk <= cpol inside the asynchronous reset branch. Out-of-context synthesis on installed xc7a35tcpg236-1 completed with exit 0. It issued Synth 8-7137 for same-priority set/reset and possible simulation mismatch. The written netlist implements SCLK using FDCE, FDPE and LDCE plus logic. Vivado also removed unused cpol_l (Synth 8-6014). The part was chosen because Stage 0 confirmed it is present and it is representative of the Artix-7 target family. This is single-module synthesis.

Proposed strategy: reset the registered clock to a constant, drive the configured idle polarity in IDLE, and guarantee that SCLK is at that level before asserting CS. Check reset/start interactions and mode switches for both CPOL values and both CPHA values. Define the desired level during reset explicitly and verify the revised inference and edge timing before adoption.

## C. Assertion completion range

A6 checks sink_start |-> ##[1:20000] xfer_done. At the sampled START edge, the chosen engine sees start. UART takes 10*baud_div cycles, SPI takes 18*spi_clk_div including setup and end hold, and the full I2C path takes 80*i2c_clk_div including START/STOP and both ACK slots. Controller captures sink_done on the next edge and SVA samples its registered xfer_done on the following edge. The proposed full-range upper bounds are 655352, 1179632 and 5242802 clk edges respectively including those two observation cycles.

Prefer a testbench countdown loaded from stable configuration at the start edge, matching the selected sink and allowing a shorter I2C address-NACK path. Keep a bounded positive obligation, fail if it expires, cancel on reset, and check that completion is correlated with an outstanding start. Test min/max divider, deadline off-by-one, early NACK, reset cancellation and intentionally suppressed done.

## D. XSim assertion execution accounting

The original cover-property action produces zero canary hits and xelab emits XSIM 43-4127. The unchanged antecedent counters, per-property pass/fail actions, A4 pass-count versus cycle-count check and deliberate negative assertion establish execution in both RTL configurations. The log checker verifies the 134 deliberate failures on 134 sink starts and separately requires zero production failures. The six functional covergroup reports are separate evidence.

## E. CDC and reset

Candidates for ASYNC_REG are UART rx_m/rx_s, SPI slave sclk_s1/sclk_s2, cs_s1/cs_s2 and mosi_s1/mosi_s2, I2C master sda_m/sda_s, and the I2C slave scl_m/scl_s and sda_m/sda_s pairs. Previous-sample edge-detect registers follow these chains. Asynchronous deassertion can violate recovery/removal and release logic on different edges; review synchronized release in the future wrapper. Require UART baud tolerance, SPI pulse widths, CS and MOSI setup/hold, and I2C SCL duty/phase, SDA setup/hold and rise times compatible with system-clock oversampling. Independent chains can reorder nearly coincident inputs. SPI master MISO is sampled directly and its received byte is unused at the bridge boundary; any retained return path needs source-synchronous timing review. Configuration requires system-clock-synchronous drive or a proper host crossing. No blanket timing exceptions were added.

## F. Invalid mode semantics

Writing 6 or 7 while unlocked stores the reserved value, flushes pending data, raises err_mode and disables routing and I2C address ACK. This is an accepted write with traffic disabled. Rejecting the write while retaining the prior active mode is a different software-visible behavior. Preserve the original semantics and tests.

## G. I2C scope

The master emits single-byte writes. The target returns to S_DATA after a data ACK and can receive additional bytes before STOP. That receive path exists in the implementation, while the regressions exercise single-byte transactions. Multi-byte support has no Stage 1 verification claim.

Stage 2 implemented the selected-ingress and queued-data lock, corrected SPI master SCLK reset, and annotated the existing synchronizers. See the [Stage 2 design improvements](stage2_design_improvements.md) and [configuration lock contract](configuration_lock_contract.md) for the current implementation. The descriptions above record the Stage 1 findings. The Stage 4 assertion-deadline update remains pending.

Stage 3 keeps all Stage 2 corrections in place and adds an independent integration regression. The production assertion deadline remains open for Stage 4. The [performance report](bridge_performance_analysis.md) records observed request, pin and completion timing, and the [coverage report](../reports/stage3/integrated_coverage_summary.txt) records the tested protocol envelope.

Stage 4 implements the configuration-aware verification deadline separately from original A6. It preserves original RTL and the legacy assertion source. Structural coverage remains open. The user accepted deferring XCRG reporting because the installed BASIC license requires PRO for that operation. All 29 native databases were preserved and verified. Synthesis preparation is conditionally approved. Complete verification sign-off remains open pending native reporting and item review. See [coverage deferral](structural_coverage_limitation.md). See [deadline derivation](configuration_aware_completion_checker.md) and [coverage methodology](rtl_code_coverage_methodology.md).

Stage 4B update (2026-11-27). Enterprise-enabled XCRG reporting succeeded. Structural coverage remains open because instance duplication, inconsistent legacy counts and changing mixed-hierarchy denominators prevent defensible all-baseline aggregation. See the [recovery results](structural_coverage_results.md).

## H. XCRG structural coverage attribution

Stage 4C reproduced native shared-line statement attribution and unstable hierarchy accounting during native merges. The production RTL remains preserved. See the [coverage audit](../reports/stage4c/coverage_accounting_audit.txt).

## I. Synthesized timing and implementation boundaries

Stage 5 passed synthesized functional verification. External delays, physical I/O, reset release and placement-aware CDC remain open. The separate Stage 4 structural coverage attribution issue remains OPEN. See the [Stage 5 sign-off](stage5_synthesis_signoff.md).

## J. Routed reset release and board constraints

Routed SDF exposed I2C slave removal violations at one external release phase. Physical deployment requires a reset-release budget, board constraints and external timing. Stage 4 structural coverage remains OPEN. See [reset analysis](reset_and_external_timing_contract.md).

Stage 6B-R adds a shared reset synchronizer and tests its routed distribution. Board deployment findings, external timing, physical CDC validation and qualified structural coverage remain open. [Stage 6B-R review](stage6br_reset_signoff.md)

## K. Stage 7 physical qualification boundaries

The virtual 100 MHz reference and the experimental 150 MHz timing-closed point retain the external timing, physical CDC and reset pulse-width limitations. The 150 MHz min-delay SDF smoke observed downstream reset assertion-edge diagnostics and UART first-stage hold diagnostics on asynchronous edges. NSTD-1, UCIO-1 and CFGBVS-1 remain open. The power estimates use tool thermal and I/O assumptions. Physical Fmax and electrical power require board evidence. Qualified structural coverage remains blocked, and the preserved historical structural results apply to the pre-hardening revision. [Stage 7 sign-off](stage7_performance_signoff.md)
