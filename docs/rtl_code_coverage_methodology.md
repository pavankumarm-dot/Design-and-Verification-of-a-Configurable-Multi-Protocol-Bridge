# Native XSim structural coverage

Installed xelab 2026.1 advertises statement, branch, condition and toggle via -cc_type sbct. The executable experiment instrumented a small DUT with a branch, compound condition and toggling output. XSim wrote xsim.codeCov/probe/xsim.CCInfo. Native reporting through xcrg returned a BASIC-versus-PRO license error and exit code zero. The workflow detects the diagnostic and also requires a nonempty report under reporting mode. Separate expression, FSM state and FSM transition switches are not advertised in the installed help; no result is claimed for them.

The coverage-enabled original suite and enhanced suite use the eleven Stage 2 RTL sources. Runtime -cov_db_name changed the functional database name but left the code database under the elaboration snapshot. Reusing a snapshot did not reliably emit another structural file. The runner elaborates a uniquely named snapshot per coverage case and checks each file. Separate unit and full-bridge elaborations are kept separate. Synthetic checker controls remain uninstrumented.

Without an authorized native report, per-module item identities, hits, denominators and uncovered locations cannot be verified. DUT-only percentages, compatible native merge, offline normalization and before/after item deltas are pending. No percentages or adjusted denominators are inferred from database existence or file size. The baseline and final databases remain available for an entitled installation. Testbench filtering must happen at the report level; raw snapshots can contain testbench data.

The following CMD commands reproduce the small capability probe in an isolated directory. The last command is expected to emit the license diagnostic on this installation.

    cd /d P:\INTERNSHIP_PROJECT
    mkdir build\stage4\manual-probe
    cd build\stage4\manual-probe
    call "P:\AMDDesignTools\2026.1\Vivado\bin\xvlog.bat" --sv ..\..\..\verification\vivado\assertions\tb_stage4_probe.sv
    call "P:\AMDDesignTools\2026.1\Vivado\bin\xelab.bat" work.tb_stage4_probe -s probe -cc_type sbct -report_assertion_pass
    call "P:\AMDDesignTools\2026.1\Vivado\bin\xsim.bat" probe -runall
    call "P:\AMDDesignTools\2026.1\Vivado\bin\xcrg.bat" -cov_db_dir . -cov_db_name probe -report_dir report -report_format text
