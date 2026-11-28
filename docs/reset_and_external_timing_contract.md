# Reset and external timing contract

The design uses active-low asynchronous reset on 296 routed sequential endpoints. Reset release requires an external clock-relative budget. SDF reproduced three removal violations at one phase and none at the tested offset phase. The measured phase is a diagnostic result and does not certify a deployment window. The synchronous host quiet window and sampled UART, SPI and I2C timing assumptions remain applicable. [Reset evidence](../reports/stage6/reset_timing_analysis.txt) [Protocol timing](../reports/stage6/protocol_timing_contract.txt)
