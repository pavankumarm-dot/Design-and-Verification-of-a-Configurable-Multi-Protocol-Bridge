# Vivado 2026.1 compatibility

The original design and testbench were compiled and elaborated without changes. Tools ran through absolute 2026.1 batch launchers in cmd.exe. The local shell did not inherit a PATH that resolved Vivado or Git. Vivado batch mode and XSim ran inside the sandbox. The Vivado version banner printed the expected build and returned 1; the independent batch Tcl run returned 0. No licensing or permission error appeared in these operations. Synthesis and implementation entitlement remain untested.

## Compilation and runtime

| Operation | Exit | Observed result |
|---|---:|---|
| vivado -version | 1 | 2026.1 64-bit, SW Build 6511674, Tool Version Limit 2026.06 |
| xvlog, xelab, xsim version | 0 each | All report 2026.1 |
| Vivado batch Tcl | 0 | Version and installed Artix-7 part catalog |
| RTL xvlog | 0 | Analyzed all eleven modules |
| RTL xelab | 0 | Built bridge_rtl for work.bridge_top |
| Testbench xvlog | 0 | Included original verification source |
| Testbench xelab | 0 | Built bridge_tb for work.tb_top; warnings 43-4127 and 43-3373 |
| Seed 1 and seed 7 | 0 each | Both printed TEST PASSED, 133 comparisons, no missing, duplicates, scoreboard or driver errors and no assertion failures |
| NEG_CTRL | 0 | 134 deliberate failures for 134 starts, twelve production checks passed |
| Isolated feature probe | 0 at each step | Dynamic dispatch returned 2, false assertion fired twice, cover property hit count stayed zero |

Each seeded run reported 108 generated and driven transactions, 25 additional scoreboard expectations and 58 directed checks. All six conversion modes were checked through pins. Each run reported 100% of the 108 functional coverage bins, zero observed vacuous checks and positive hit counts for all twelve production properties. Code coverage was not measured in Stage 0. Historical standalone UART, SPI and I2C test totals and 1302 pin checks were not independently rerun.

## Feature matrix

| Feature | Classification | Evidence or required adaptation |
|---|---|---|
| Classes, typed mailboxes, queues, constructors, fork/join_none, virtual interfaces | Supported and tested | Unmodified generator, driver, monitor and scoreboard completed both seeded runs |
| Inheritance | Supported and tested in probe | Original classes have no extends clauses. Isolated base handle dispatched to derived override |
| rand, inside and dist constraints, randomize and per-object srandom | Supported and tested | Both original seeded scenarios reached end of regression. Solver distribution and cross-simulator sequence equivalence were not measured |
| Class covergroups, explicit coverpoints, crosses, sample and get_inst_coverage | Supported and tested | Six groups reported coverage, including three crosses and all error bins |
| Concurrent assert property, disable iff, implication, bounded delay and sampled-value functions | Supported and tested | Twelve properties reported nonzero antecedent hits, production failures were zero and negative control fired |
| Concurrent cover property with action block | Unsupported based on actual diagnostics | Warning XSIM 43-4127 and zero hit counts in original and isolated probe. Retain twelve assertions, plain antecedent counters, A4 execution check and negative control. If a canary is required in XSim, use a separately tested assertion action or equivalent accounting |
| Interface clocking blocks | Supported and tested | Driver used cb with input #1step and output #1 for configuration. All register readbacks passed |
| Includes and hierarchy references | Supported and tested | Original include tree and DUT internals referenced by bridge_sva elaborated and ran |
| Explicit packages | Not yet verified | Original has no user-declared package; xelab built the implicit unit package |
| Seed and negative-control plusargs | Supported and tested with launcher adaptation | Quote "SEED=7" in CMD. Unquoted equals was split and xsim printed usage with exit 0. Warning XSIM 43-3373 flags void-cast value-plusargs usage, but logged seeds were correct |
| VCD tasks and finish | Supported and tested | Dump file produced and normal finish logged. Machine-readable verdict and watchdog exit status require adaptation |
| Code coverage instrumentation | Not yet verified | No code-coverage run or report audit |

## Scheduling and source order

Compile design.sv first, then compile testbench.sv with the repository root on the include path. Its textual include order is interface, transaction, generator, driver, monitor, scoreboard, environment, directed, test and assertions. Compiling the include files separately can duplicate declarations and change compilation-unit macro visibility. The repository has no Xcelium invocation script or simulator-specific system task in source. I2C uses resolved pull-up nets and hierarchical SVA taps into DUT internals.

Initial reset releases on a clock posedge in the active region. Potential races remain between SPI monitor threads if CS and SCLK change together and across I2C monitor threads if SDA and SCL events coincide. The shared configuration mirror relies on waiting for idle before update. The directed reset uses an explicit delay offset. The original regression passed with its actual stimulus spacing; phase-stressed scheduling and asynchronous edges remain review items.

## Reproduce from CMD

```bat
cd /d P:\INTERNSHIP_PROJECT
if not exist build\stage0-manual mkdir build\stage0-manual
cd build\stage0-manual
set "V26=P:\AMDDesignTools\2026.1\Vivado\bin"
call "%V26%\vivado.bat" -version
call "%V26%\xvlog.bat" --sv ..\..\design.sv
call "%V26%\xelab.bat" work.bridge_top -s bridge_rtl
call "%V26%\xvlog.bat" --sv -i ..\.. ..\..\testbench.sv
call "%V26%\xelab.bat" work.tb_top -s bridge_tb
call "%V26%\xsim.bat" bridge_tb -runall -testplusarg "SEED=1"
call "%V26%\xsim.bat" bridge_tb -runall -testplusarg "SEED=7"
call "%V26%\xsim.bat" bridge_tb -runall -testplusarg NEG_CTRL
```

The audited runs used a two-line Tcl script with run all and exit, the HDL 50 ms watchdog, a 120 s per-simulation wall-clock limit, and isolated output under build/stage0. The part query used get_parts and FAMILY in batch mode. Logs in reports/stage0 append the actual process exit codes. To reproduce the isolated claim, clock an unconditional false assert property and an unconditional true cover property, each with its own action counter, across two rising edges. The inherited class probe calls an overridden virtual method through its base handle.
