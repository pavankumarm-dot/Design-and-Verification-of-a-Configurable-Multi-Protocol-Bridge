# Stage 4 advanced verification

The Stage 3 commit is the functional reference. Stage 4 adds optional bind-only verification modules for the modular bridge. Baseline simulations retain the original source selection, including the unchanged original assertion file. The enhanced integrated and enhanced legacy runs are separate selections in run_full_verification.ps1.

The completion obligation is checked in system-clock cycles using configuration captured at start. Native concurrent properties and procedural invariant/accounting checks have separate identifiers. Synthetic fault controls run in separate tops. The structural instrumentation writes native XSim databases under build/stage4. The installed BASIC license prevents xcrg from reporting them.

See the [completion checker](configuration_aware_completion_checker.md), [assertion inventory](assertion_inventory.md), [coverage methodology](rtl_code_coverage_methodology.md) and [sign-off](verification_signoff.md). Raw simulator output and machine-readable receipts are under reports/stage4.
