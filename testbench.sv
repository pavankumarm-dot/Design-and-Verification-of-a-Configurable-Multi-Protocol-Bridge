`timescale 1ns/1ps
`include "interface.sv"
`include "transaction.sv"
`include "generator.sv"
`include "driver.sv"
`include "monitor.sv"
`include "scoreboard.sv"
`include "environment.sv"
`include "directed.sv"
`include "test.sv"
`include "assertions.sv"

module tb_top;
    logic clk = 0;
    always #(`CLK_NS/2) clk = ~clk;

    bridge_if vif (clk);

    tri1  scl_a, sda_a;
    tri1  scl_b, sda_b;
    wire  bm_scl_o, bm_sda_o, ea_sda_o, bs_sda_o;

    assign scl_a = bm_scl_o ? 1'bz : 1'b0;
    assign sda_a = bm_sda_o ? 1'bz : 1'b0;
    assign sda_a = ea_sda_o ? 1'bz : 1'b0;

    assign scl_b = vif.xm_scl_o ? 1'bz : 1'b0;
    assign sda_b = vif.xm_sda_o ? 1'bz : 1'b0;
    assign sda_b = bs_sda_o     ? 1'bz : 1'b0;

    assign vif.scl_a_s = scl_a;
    assign vif.sda_a_s = sda_a;
    assign vif.scl_b_s = scl_b;
    assign vif.sda_b_s = sda_b;

    bridge_top dut (
        .clk(clk), .rst_n(vif.rst_n),
        .cfg_we(vif.cfg_we), .cfg_addr(vif.cfg_addr),
        .cfg_wdata(vif.cfg_wdata), .cfg_rdata(vif.cfg_rdata),
        .uart_rxd(vif.uart_rxd), .uart_txd(vif.uart_txd),
        .spi_s_sclk(vif.x_sclk), .spi_s_mosi(vif.x_mosi),
        .spi_s_cs_n(vif.x_cs_n), .spi_s_miso(vif.x_miso),
        .spi_m_sclk(vif.b_sclk), .spi_m_mosi(vif.b_mosi),
        .spi_m_cs_n(vif.b_cs_n), .spi_m_miso(1'b0),
        .i2c_m_scl_o(bm_scl_o), .i2c_m_sda_o(bm_sda_o), .i2c_m_sda_i(sda_a),
        .i2c_s_scl_i(scl_b), .i2c_s_sda_i(sda_b), .i2c_s_sda_o(bs_sda_o),
        .busy(vif.busy));

    i2c_slave u_ext_target (
        .clk(clk), .rst_n(vif.rst_n),
        .own_addr(vif.ea_own), .rx_ready(vif.ea_ready),
        .scl_i(scl_a), .sda_i(sda_a), .sda_o(ea_sda_o),
        .rx_data(), .rx_valid(), .addr_hit(), .nack_sent(), .busy());

    bridge_sva sva_i (
        .clk(clk), .rst_n(vif.rst_n),
        .mode(dut.mode), .mode_valid(dut.mode_valid),
        .src_valid(dut.src_valid), .rej_activity(dut.rej_activity),
        .err_mode_q(dut.u_ctl.err_mode),
        .uart_start(dut.uart_start), .spi_start(dut.spi_start),
        .i2c_start(dut.i2c_start), .sink_start(dut.sink_start),
        .sink_busy(dut.sink_busy), .xfer_done(dut.xfer_done),
        .fifo_full(dut.fifo_full), .fifo_empty(dut.fifo_empty),
        .fifo_count(dut.fifo_count), .fifo_rd(dut.fifo_rd),
        .fifo_ovf(dut.fifo_ovf), .fifo_unf(dut.fifo_unf),
        .c_busy(dut.c_busy), .uart_txd(vif.uart_txd),
        .b_cs_n(vif.b_cs_n), .b_sclk(vif.b_sclk), .cpol(dut.cpol),
        .bm_scl_o(bm_scl_o), .bm_sda_o(bm_sda_o),
        .scl_a(scl_a), .sda_a(sda_a),
        .i2c_m_state(dut.u_im.state), .i2c_src_en(dut.i2c_src_en),
        .bs_sda_o(bs_sda_o));

    base_test t;
    int sva_fails;
    int n_checked;

    // Waveform window in ns. Edit the two numbers to look at a different part of the run.
    int wave_start = 2227000;
    int wave_len   = 15000;
    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, tb_top);
        $dumpoff;
        #(wave_start);
        $dumpon;
        #(wave_len);
        $dumpoff;
    end

    initial begin
        vif.rst_n = 0;
        vif.cfg_we = 0; vif.cfg_addr = 0; vif.cfg_wdata = 0;
        vif.uart_rxd = 1;
        vif.x_sclk = 0; vif.x_mosi = 0; vif.x_cs_n = 1;
        vif.xm_scl_o = 1; vif.xm_sda_o = 1;
        vif.ea_own = 7'h42; vif.ea_ready = 1;

        repeat (5) @(posedge clk);
        vif.rst_n = 1;
        repeat (5) @(posedge clk);

        t = new(vif);
        t.run();
        sva_fails = sva_i.report();
        n_checked = t.env.scb.checked;

        if (t.problems == 0 && sva_fails == 0) $display("TEST PASSED: %0d transactions, 0 scoreboard problems, 0 assertion failures", n_checked);
        else $display("TEST FAILED: %0d transaction problem(s), %0d assertion failure(s)", t.problems, sva_fails);
        $finish;
    end

    initial begin
        #50000000;
        $display("FAIL: global watchdog timeout");
        $finish;
    end
endmodule