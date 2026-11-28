# Known limitations

1. Qualified structural coverage is blocked by demonstrated XSim/XCRG accounting anomalies. The 29 preserved structural databases predate reset hardening.
2. Basys 3 pin assignments and external input/output constraints remain unspecified. NSTD-1, UCIO-1 and CFGBVS-1 remain open.
3. Physical protocol CDC and reset pulse-width budgets remain unqualified. First-stage synchronizer timing exposure remains.
4. Stage 6B-R downstream assertion-edge SDF diagnostics remain documented. Stage 7's 150 MHz SDF smoke also recorded asynchronous UART first-stage hold diagnostics.
5. The 150 MHz experimental build has reduced functional verification. Physical Fmax remains unmeasured.
6. All power figures are Vivado estimates under model assumptions. SAIF mapping is incomplete and uses probabilistic activity for the remainder.
7. Physical programming, board testing and electrical power measurements remain pending.
8. A historical sandbox timeout test rejected a late simulator run. Process-tree cleanup was denied and the bounded fixture exited on its own timer.

See [Stage 4C evidence](stage4c_verification_signoff.md), [final engineering disposition](final_engineering_signoff.md) and [future hardware validation](future_hardware_validation.md).
