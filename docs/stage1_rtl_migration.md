# Stage 1 RTL migration

The original project starts at commit 00fda40 and Stage 1 starts from Stage 0 commit 7e5b10e on vivado-migration. All twelve original SystemVerilog files remain at repository root. The extracted RTL preserves module bodies, comments, parameters, timing, state machines, resets and instance names. The class-based verification entry point and includes are the original files.

    /
      design.sv and the original eleven verification files
      rtl/                    Eleven extracted RTL modules
      verification/vivado/    Reserved for Vivado-specific verification work
      scripts/                Project and regression entry points and checks
      docs/                   Stage 0 and Stage 1 documentation
      reports/stage0/         Original environment and XSim evidence
      reports/stage1/         Structural, regression and diagnostic evidence
      build/                  Ignored projects, snapshots, waveform and probe artifacts

The modular and baseline run directories have independent compilation libraries and snapshots. The generated project uses extracted RTL for synthesis and extracted RTL plus the original testbench for simulation. The temporary Artix-7 project validates file sets without launching a synthesis run. The separate SPI diagnostic synthesizes one module out of context.

Approval is required before functional corrections. Prioritize the SPI reset implementation, the ingress configuration-lock contract and long-divider assertion tests. Full bridge synthesis, device constraints, implementation and physical validation remain future work.
