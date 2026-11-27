Development-only failures were reproduced and corrected in verification code:
- Initialize four-state timing arrays before measuring maximum latency.
- Wait for the last UART handoff before reading STATUS.
- Drain random groups before issuing their next configuration writes.
- Restore the configured UART divider after an unselected-ingress test.
A separate waveform-launch manifest run emitted Vivado Common 17-354 while opening a tool file. A fresh sequential launch succeeded.
The raw logs here preserve these failures. No DUT or legacy oracle changes were made.
