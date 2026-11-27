# Structural coverage reporting limitation

**Stage 4: PARTIAL — functional and assertion verification passed; structural coverage reporting deferred due to license restriction.**

Synthesis preparation is conditionally approved with this limitation documented. Complete verification sign-off remains open. This decision authorizes no Stage 5 execution or synthesis during closeout.

The [database manifest](../reports/stage4/coverage_database_manifest.csv) records 29 verified native files totaling 1,462,678 bytes. Each file matches the original Stage 4 size and SHA-256 and remains under ignored build/stage4. The manifest identifies the original RTL by commit, Git tree and source-hash evidence. It records the actual elaboration command for each scenario. Seed N/A denotes directed stimulus without a seed argument.

## Reproduce database generation

From the repository root in PowerShell with Vivado 2026.1, SW Build 6511674:

```powershell
$env:BRIDGE_VIVADO_BIN = 'P:\AMDDesignTools\2026.1\Vivado\bin'
& .\scripts\run_full_verification.ps1 -Suite integrated,legacy,unit -Checker Original -Seeds 1,7,42,123,2026 -Coverage -TimeoutSeconds 600
& .\scripts\run_full_verification.ps1 -Suite closure -Coverage -TimeoutSeconds 600
```

These commands create fresh run directories and validate 28 original-suite databases and one closure database. Each scenario uses its own coverage snapshot and requests statement, branch, condition and toggle instrumentation through -cc_type sbct. The existing databases were verified in place during closeout.

## Recorded reporter invocation

The reporter ran from build/stage4/run-fbea1c940ca94c9bb79309c8b811bef1/closure. The batch command was:

```bat
call "P:\AMDDesignTools\2026.1\Vivado\bin\xcrg.bat" -cov_db_dir . -report_dir coverage-report -report_format text > "P:\INTERNSHIP_PROJECT\build\stage4\run-fbea1c940ca94c9bb79309c8b811bef1\closure\report.log" 2>&1
```

XCRG reported that the Vivado Simulator BASIC license does not meet the requirement to run the code coverage report generator and requested a PRO license. The launcher returned exit zero despite that diagnostic. The Stage 4 runner rejected the report. [Raw XCRG log](../reports/stage4/report-license-check/closure/report.log)

## Generate reports later

1. Use an appropriately entitled Vivado installation. Prefer the recorded 2026.1 build for the first import attempt. Database compatibility across versions or installations is unverified.
2. Copy the needed run directories while preserving the xsim.codeCov layout, then verify each copied file against the manifest. Start with one snapshot and keep the preserved evidence intact.
3. From the originating suite directory containing xsim.codeCov, run the licensed reporter. For example, for the smoke snapshot:

   ```bat
   call "<licensed Vivado bin>\xcrg.bat" -cov_db_dir . -cov_db_name cov_smoke_1 -report_dir coverage-report-smoke -report_format text
   ```

4. Check diagnostics and confirm that the report is nonempty, contains the requested metrics and corresponds to the expected DUT hierarchy and RTL sources. This import and report verification remain pending. If the licensed installation cannot read the retained files, regenerate the databases from the recorded sources and commands.
5. Review DUT-only raw counts and uncovered items before any exclusions. Establish native merge compatibility before combining snapshots, and keep unit and full-bridge hierarchies separate where equivalence is unverified. Retain the raw denominators before considering adjusted coverage.

Structural percentages, uncovered-item counts, and item-level closure remain unverified. The functional and assertion results remain unchanged.

Stage 4B update (2026-11-27). The Enterprise evaluation resolved the reporting restriction. See [the recovery evidence](stage4b_structural_coverage_recovery.md) for the remaining aggregation limitations.
