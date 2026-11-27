# Structural coverage reporting workflow

Run from `P:\INTERNSHIP_PROJECT` in PowerShell with the Vivado 2026.1 installation and an active reporting entitlement.

```powershell
$probe = & scripts/run_structural_coverage.ps1 -Probe
$recovery = & scripts/run_structural_coverage.ps1 -MergeGroups
python scripts/check_structural_coverage.py "$recovery/index.csv" --diagnostic --output "$recovery/counts.csv"
& scripts/run_full_verification.ps1 -Suite flush_handoff -BuildStage stage4b -Coverage
& scripts/run_full_verification.ps1 -Suite unit,integrated,legacy,controls,rulecontrols,closure,fixed -BuildStage stage4b
& scripts/run_full_verification.ps1 -Checker Original -Suite legacy -BuildStage stage4b
& scripts/run_integration_tests.ps1 -Tests all
python scripts/test_structural_coverage_checker.py reports/stage4b/individual_database_results.csv
```

Individual and diagnostic native merge commands are recorded in the Stage 4B CSV indexes. Execute each command from a fresh output directory. The report generator uses separate report and merge directories and preserves originals. The strict Python checker rejects impossible counts. The diagnostic option keeps those rows with blank counts and explicit reasons. Original database reproduction commands remain in the Stage 4 coverage manifest and workflow. Open each HTML report at `report/codeCoverageReport/dashboard.html`. Generated reports, logs and databases are ignored under `build/`.

To reproduce rejection of the native mixed-hierarchy union, run:

```powershell
python scripts/check_structural_coverage.py reports/stage4b/coverage_merge_compatibility.csv reports/stage4b/targeted_closure_results.csv --diagnostic --compare merge-tb_bridge_integrated integrated-plus-both-closures --output build/stage4b/check-union.csv
```

The expected exit is nonzero because coverage counts decrease when additional snapshots are included. Exact standalone and mixed-hierarchy merge arguments appear in the `Command` column of `targeted_closure_results.csv`. Prefix those arguments with the absolute `xcrg.bat` launcher and run in a fresh isolated directory to reproduce the reports.
