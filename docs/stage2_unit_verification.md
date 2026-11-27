# Stage 2 unit verification

The unit runner builds each selected top independently using the modular RTL manifest. The independent pin models exercise UART framing, SPI data and edge polarity, and open-drain I2C address, data, ACK and STOP. FIFO uses a queue and deterministic xorshift seed 8340a2eb. The register test checks the readback model after every directed command. The separate configuration-lock integration bench uses original external bridge pins and internal handoff markers to place writes precisely.

    .\scripts\run_unit_tests.cmd
    .\scripts\run_unit_tests.cmd -Tests config_lock
    .\scripts\run_unit_tests.cmd -Tests fifo -InjectFailure
    .\scripts\run_xsim.cmd -Configuration Modular

The injected run is expected to report FAIL and exit 1 even though XSim exits 0. The runner requires exactly one positive-check, zero-failure terminal record followed by ordinary simulator finish, and rejects simulator error records. Test artifacts and waveforms remain under build/stage2; run directories and per-test logs are unique. Existing build/stage1 is still the location used by the legacy runner.

The maximum-divider tests use independent unit watchdogs. UART TX checks exactly ten bit periods after start, SPI checks eighteen divider periods from CS falling to done, and the ACKed I2C master checks eighty divider periods from the request to done. If SPI must align polarity on the request edge, add one clock from request to CS. Stage 4 should verify the deadline at bridge handshakes, including controller and assertion observation latency, possible SPI alignment, ACK/NACK paths, and reset cancellation. The original A6 deadline and production properties remain in use for the legacy regression.
