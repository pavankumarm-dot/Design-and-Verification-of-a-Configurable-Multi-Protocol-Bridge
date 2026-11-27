# Synthesized design architecture

The elaborated hierarchy comprises eleven modules and 55 port bits. Default synthesis rebuilds hierarchy and shares combinational resources across modules. The 8 x 8 FIFO maps to distributed memory with four-bit pointer flip-flops. All seven synchronizer pairs retain their ASYNC_REG attributes and direct Q-to-D links.

Vivado extracted five FSMs. The bridge controller uses one-hot encoding. UART RX/TX, SPI master and I2C master use sequential encodings. I2C slave retains plain state flip-flops, and SPI slave uses edge logic and a bit counter. [FIFO analysis](../reports/stage5/fifo_synthesis_analysis.txt) [FSM analysis](../reports/stage5/fsm_synthesis_analysis.txt) [Synchronizer inventory](../reports/stage5/synchronizer_inventory.csv)
