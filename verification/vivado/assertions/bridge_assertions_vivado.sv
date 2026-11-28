bind bridge_top bridge_completion_checker completion_guard(
    .clk(clk),.rst_n(internal_rst_n),.start(sink_start),.complete(xfer_done),.route(mode),
    .baud_div(baud_div),.spi_div(spi_clk_div),.i2c_div(i2c_clk_div),
    .spi_needs_alignment(spi_m_sclk!=cpol),.addr_nack(i2c_nack_a),
    .engine_done({i2c_done,spi_done,uart_done})
);

bind bridge_top bridge_invariant_checker invariant_guard(
    .clk(clk),.rst_n(internal_rst_n),.route(mode),.starts({i2c_start,spi_start,uart_start}),
    .start(sink_start),.done(xfer_done),.source_valid(src_valid),.busy(c_busy),
    .sink_busy(sink_busy),.sink_done(sink_done),.state(u_ctl.state),
    .full(fifo_full),.empty(fifo_empty),.pop(fifo_rd),.flush(fifo_flush),.overflow(fifo_ovf),.underflow(fifo_unf),
    .count(fifo_count),.write_pointer(u_fifo.wr_ptr),.read_pointer(u_fifo.rd_ptr),
    .cfg_we(cfg_we),.cfg_rej(cfg_rej),.cfg_lock(cfg_lock),.clear_flags(clr_status),
    .cfg_addr(cfg_addr),.cfg_wdata(cfg_wdata),.cfg_rdata(cfg_rdata),.status(status),
    .baud_div(baud_div),.spi_div(spi_clk_div),.i2c_div(i2c_clk_div),
    .spi_cfg({cpha,cpol}),.i2c_addr(i2c_addr),
    .ingress_active({i2c_rx_active,spi_rx_active,uart_rx_active}),
    .mode_error(mode_err),.rejected_activity(rej_activity),.uart_error(uart_rx_err),
    .source_error(src_err),.sink_nack(sink_nack),.uart_txd(uart_txd),
    .uart_valid(uart_rx_valid),.uart_busy(uart_busy),.spi_cs(spi_m_cs_n),
    .spi_sclk(spi_m_sclk),.cpol(cpol),.spi_abort(spi_abort),.spi_valid(spi_rx_valid),
    .scl_release(i2c_m_scl_o),.sda_release(i2c_m_sda_o),.sda_in(i2c_m_sda_i),
    .i2c_src_en(i2c_src_en),.i2c_slave_release(i2c_s_sda_o),
    .i2c_nack_addr(i2c_nack_a),.i2c_nack_data(i2c_nack_d),
    .i2c_valid(i2c_rx_valid),.i2c_no_capacity(i2c_nack_sent),.i2c_state(u_im.state)
);

module bridge_native_assertions(
    input logic clk,rst_n,mode_valid,src_valid,uart_txd,
    input logic [2:0] starts
);
    longint unsigned ticks=0, route_hits=0, invalid_hits=0, uart_hits=0;
    int route_fails=0,invalid_fails=0,uart_fails=0;
    always @(posedge clk) if(rst_n) begin
        ticks++;
        if(starts!=0) route_hits++;
        if(!mode_valid) invalid_hits++;
        if(starts[0]) uart_hits++;
    end
    one_start: assert property(@(posedge clk) disable iff(!rst_n) $onehot0(starts))
        else begin route_fails++; $display("ASSERT_FAIL N_ROUTE_ONEHOT"); end
    invalid_quiet: assert property(@(posedge clk) disable iff(!rst_n)
        !mode_valid |-> (starts==0 && !src_valid))
        else begin invalid_fails++; $display("ASSERT_FAIL N_INVALID_QUIET"); end
    uart_start_bit: assert property(@(posedge clk) disable iff(!rst_n) starts[0] |=> !uart_txd)
        else begin uart_fails++; $display("ASSERT_FAIL N_UART_START"); end
    final begin
        $display("RULE_REPORT,R_NATIVE_ONEHOT,%0d,%0d,%0d",ticks,route_hits,route_fails);
        $display("RULE_REPORT,R_NATIVE_INVALID,%0d,%0d,%0d",ticks,invalid_hits,invalid_fails);
        $display("RULE_REPORT,R_NATIVE_UART,%0d,%0d,%0d",ticks,uart_hits,uart_fails);
    end
endmodule

bind bridge_top bridge_native_assertions native_guard(
    .clk(clk),.rst_n(internal_rst_n),.mode_valid(mode_valid),.src_valid(src_valid),
    .uart_txd(uart_txd),.starts({i2c_start,spi_start,uart_start})
);
