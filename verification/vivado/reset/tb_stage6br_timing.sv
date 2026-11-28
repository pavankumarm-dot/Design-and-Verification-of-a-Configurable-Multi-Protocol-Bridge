`timescale 1ns/1ps
module tb_stage6br_timing;
    bit clk, rst_n, cfg_we;
    bit rxd = 1;
    logic [2:0] cfg_addr = 1;
    logic [15:0] cfg_wdata = 16'd27;
    wire [15:0] cfg_rdata;
    wire txd, spi_m_sclk, spi_m_mosi, spi_m_cs_n, spi_s_miso;
    wire scl, sda, slave_sda, busy;
    wire [24:0] public_state = {cfg_rdata, txd, spi_m_sclk, spi_m_mosi,
        spi_m_cs_n, spi_s_miso, scl, sda, slave_sda, busy};
    bit observe;
    int unknown_events, spi_starts;
    always @(negedge spi_m_cs_n) if (observe && rst_n) spi_starts++;
    always #5 clk = ~clk;
    bridge_top dut(.clk(clk), .rst_n(rst_n), .cfg_we(cfg_we),
        .cfg_addr(cfg_addr), .cfg_wdata(cfg_wdata), .cfg_rdata(cfg_rdata),
        .uart_rxd(rxd), .uart_txd(txd), .spi_s_sclk(1'b0), .spi_s_mosi(1'b0),
        .spi_s_cs_n(1'b1), .spi_s_miso(spi_s_miso), .spi_m_sclk(spi_m_sclk),
        .spi_m_mosi(spi_m_mosi), .spi_m_cs_n(spi_m_cs_n), .spi_m_miso(1'b0),
        .i2c_m_scl_o(scl), .i2c_m_sda_o(sda), .i2c_m_sda_i(1'b1),
        .i2c_s_scl_i(1'b1), .i2c_s_sda_i(1'b1), .i2c_s_sda_o(slave_sda),
        .busy(busy));

    always @(public_state)
        if (observe && $isunknown(public_state)) unknown_events++;

`ifdef STAGE6BR_OBSERVE_MAPPED
    always @(dut.u_reset.release_pipe) if (observe) begin
        $display("MAPPED_RESET_PS,%0.0f,%b", $realtime / 1ps, dut.u_reset.release_pipe);
        if ($isunknown(dut.u_reset.release_pipe)) $display("MAPPED_RESET_UNKNOWN");
    end
`endif

    task automatic check_defaults();
        if (public_state !== {16'd16, 9'b100101110})
            $fatal(1, "Reset defaults or idle outputs incorrect: %h", public_state);
    endtask

    initial begin
        int phase_ps, assertion_ps;
        phase_ps = 0;
        assertion_ps = -1;
        if ($value$plusargs("PHASE_PS=%d", phase_ps)) begin end
        if ($value$plusargs("ASSERTION_PS=%d", assertion_ps)) begin end
        if (phase_ps < 0 || phase_ps >= 10000 || assertion_ps >= 10000)
            $fatal(1, "Invalid phase");
        #290;
        observe = 1;
        if ($isunknown(public_state)) unknown_events++;
        #(10 + phase_ps * 1ps);
        rst_n <= 1;
        $display("RESET_RELEASE_PS=%0.0f", $realtime / 1ps);
        #(100 - phase_ps * 1ps);
        check_defaults();
        cfg_we = 1;
        #10;
        cfg_we = 0;
        #100;
        if (cfg_rdata !== 16'd27) $fatal(1, "Bad configuration write/readback");
        if (assertion_ps >= 0) begin
            #(assertion_ps * 1ps);
            rst_n <= 0;
            #30;
            check_defaults();
            rst_n <= 1;
            #70;
            check_defaults();
        end
        if ($test$plusargs("ACTIVE_RESET")) begin
            // Transfer a zero byte at the configured 27-cycle UART rate.
            rxd = 0;
            #2430;
            rxd = 1;
            wait (spi_m_cs_n === 0);
            #22ns;
            rst_n <= 0;
            #40;
            check_defaults();
            rst_n <= 1;
            #12ns;
            rst_n <= 0;
            #40;
            check_defaults();
            rst_n <= 1;
            #100;
            check_defaults();
            if (spi_starts != 1) $fatal(1, "Unexpected SPI start after interrupted transfer");
            @(negedge clk);
            cfg_we = 1;
            #10;
            cfg_we = 0;
            #50;
            if (cfg_rdata !== 16'd27) $fatal(1, "Active reset recovery configuration");
            fork
                begin
                    byte recovery_payload = 8'ha5;
                    rxd = 0;
                    #270;
                    for (int bit_index=0; bit_index<8; bit_index++) begin
                        rxd = recovery_payload[bit_index];
                        #270;
                    end
                    rxd = 1;
                    #270;
                end
                begin
                    byte decoded;
                    @(negedge spi_m_cs_n);
                    for (int bit_index=7; bit_index>=0; bit_index--) begin
                        @(posedge spi_m_sclk);
                        #1;
                        decoded[bit_index] = spi_m_mosi;
                    end
                    @(posedge spi_m_cs_n);
                    if (decoded !== 8'ha5) $fatal(1, "Routed recovery payload %h", decoded);
                end
            join
            #100;
            if (spi_starts != 2 || busy !== 0) $fatal(1, "Routed recovery did not drain");
            $display("ACTIVE_RESET_PASS");
        end
        $display("PUBLIC_UNKNOWN_EVENTS=%0d", unknown_events);
        $display("STAGE6BR_TIMING_SMOKE_PASS");
        $finish;
    end
    initial #10000 $fatal(1, "Timing smoke timeout");
endmodule
