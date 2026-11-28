# FPGA resource characterization

The corrected 100 MHz route uses 344 of 20,800 LUTs and 298 of 41,600 flip-flops. Of the LUTs, 338 implement logic and six implement distributed memory. Twelve RAM primitive BELs are paired across six physical LUT positions in two occupied SLICEM sites. Vivado reports 134 used slices, 42 CARRY4, one BUFG, 54 bonded IOBs, and zero BRAM or DSP blocks. The public port inventory contains 55 bits. Sixteen placed registers form eight synchronizer pairs.

Stage 6B-R added two LUTs and two flip-flops versus the Stage 6 route. The 150 MHz experiment uses 343 LUTs and 298 flip-flops. Vivado's routed hierarchy attributes 133 LUTs and 60 FFs to configuration registers and 51 LUTs and 47 FFs to the I2C master. Remaining module-level attribution is limited by optimization and hierarchy flattening. The root row is inclusive.

- [Resource counts and capacities](../reports/stage7/resource_utilization.csv)
- [Native hierarchical counts](../reports/stage7/hierarchical_resource_utilization.csv)
- [Historical comparison](../reports/stage7/historical_resource_comparison.csv)
