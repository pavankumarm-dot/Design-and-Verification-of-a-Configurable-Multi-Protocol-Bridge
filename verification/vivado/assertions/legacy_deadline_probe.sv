bind bridge_top bridge_sva legacy_deadline_probe(
    .clk(clk),.rst_n(rst_n),.mode(mode),.mode_valid(mode_valid),.src_valid(src_valid),
    .rej_activity(rej_activity),.err_mode_q(u_ctl.err_mode),.uart_start(uart_start),
    .spi_start(spi_start),.i2c_start(i2c_start),.sink_start(sink_start),
    .sink_busy(sink_busy),.xfer_done(xfer_done),.fifo_full(fifo_full),.fifo_empty(fifo_empty),
    .fifo_count(fifo_count),.fifo_rd(fifo_rd),.fifo_ovf(fifo_ovf),.fifo_unf(fifo_unf),
    .c_busy(c_busy),.uart_txd(uart_txd),.b_cs_n(spi_m_cs_n),.b_sclk(spi_m_sclk),.cpol(cpol),
    .bm_scl_o(i2c_m_scl_o),.bm_sda_o(i2c_m_sda_o),.scl_a(i2c_m_scl_o),.sda_a(i2c_m_sda_i),
    .i2c_m_state(u_im.state),.i2c_src_en(i2c_src_en),.bs_sda_o(i2c_s_sda_o)
);
module stage4_legacy_evidence(input int timeout_failures);
    final $display("LEGACY_FIXED_FAILURES=%0d",timeout_failures);
endmodule
bind bridge_top stage4_legacy_evidence fixed_evidence(.timeout_failures(legacy_deadline_probe.fails[5]));
