`timescale 1ns/1ps
module tb_stage6_timing;
    bit clk, rst_n, cfg_we;
    logic [2:0] cfg_addr = 1;
    logic [15:0] cfg_wdata = 16'd27;
    wire [15:0] cfg_rdata;
    wire txd, cs_n, scl, sda;
    always #5 clk = ~clk;
    bridge_top dut(.clk(clk), .rst_n(rst_n), .cfg_we(cfg_we),
        .cfg_addr(cfg_addr), .cfg_wdata(cfg_wdata), .cfg_rdata(cfg_rdata),
        .uart_rxd(1'b1), .uart_txd(txd), .spi_s_sclk(1'b0), .spi_s_mosi(1'b0),
        .spi_s_cs_n(1'b1), .spi_m_cs_n(cs_n), .spi_m_miso(1'b0),
        .i2c_m_scl_o(scl), .i2c_m_sda_o(sda), .i2c_m_sda_i(1'b1),
        .i2c_s_scl_i(1'b1), .i2c_s_sda_i(1'b1));

    initial begin
        // Keep protocol inputs idle. Release reset and exercise the host away
        // from clock edges after the default UNISIM startup sequence.
        int reset_offset=0;
        if ($value$plusargs("RESET_OFFSET=%d",reset_offset)) begin end
        if (reset_offset<0 || reset_offset>9) $fatal(1,"invalid test phase");
        #(300+reset_offset);
        rst_n = 1;
        #(100-reset_offset);
        if (cfg_rdata !== 16'd16 || {txd,cs_n,scl,sda} !== 4'b1111)
            $fatal(1,"bad reset/idle");
        cfg_we = 1;
        #10;
        cfg_we = 0;
        #100;
        if (cfg_rdata !== 16'd27) $fatal(1,"bad configuration readback");
        $display("STAGE6_TIMING_SMOKE_PASS");
        $finish;
    end
    initial #1000 $fatal(1,"timing smoke timeout");
endmodule
