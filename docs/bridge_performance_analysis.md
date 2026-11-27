# Integrated bridge performance

The system clock period is 10 ns. Derived rates assume a 100 MHz simulation clock. This is neither FPGA timing closure nor achieved board throughput.

Source start is the pin start assertion. Source duration ends at the completion of the stimulus task. For UART this is the end of the stop symbol; for SPI and I2C it includes the documented trailing source guard. The FIFO handoff, dequeue, sampled sink start and sampled controller completion are separate diagnostic samples. On fast UART the destination can start before the trailing source stop/guard finishes, so source-end to handoff can be negative. Payload and egress verdicts remain pin-based.

UART destination duration spans ten symbols from TXD start. SPI spans CS falling to CS rising, including setup and hold. I2C spans START to STOP. Terminal ACKed I2C engine completion spans 80 divider clocks from its start request, whereas START to STOP spans 77. The UART engine expects 10 divider clocks, and SPI expects 18 from CS, with one extra request-to-CS clock if idle polarity needs alignment. FIFO dequeue to sampled start is one clock. Controller status observation is later than each engine's done and can differ from pin completion.

Maximum deadlines include the entire generated source residence, full destination engine bound and a 32-clock allowance for CDC, FIFO, controller, alignment and observation. The report records measured cycle counts and headroom. For each 32-frame burst, report full end-to-end rate and an interior inter-completion rate from samples 5 through 28. Controlled-overload rates use complete 12-frame stimulus and drain windows with nine delivered single-byte payloads.

CSV output includes the assumptions, observed min/mean/max latency, per-sample stages, steady state and overload results. Additional rate/phase sweeps would characterize sensitivity beyond these samples.

Regenerate timing data with scripts/read_integration_performance.ps1 -LogDirectory reports/stage3/integrated. The analytical steady-state comparison uses each scheduled source-frame period because the sink service is faster in these six bursts.
