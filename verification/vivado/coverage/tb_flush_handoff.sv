`timescale 1ns/1ps
module tb_flush_handoff;
    bit clk, rst_n, cfg_we, sclk, mosi;
    bit cs_n=1;
    logic [2:0] cfg_addr;
    logic [15:0] cfg_wdata;
    wire [15:0] cfg_rdata;
    wire txd;
    int uart_starts;
    always #5 clk = ~clk;
    always @(negedge txd) if (rst_n) uart_starts++;
    initial #200000 $fatal(1,"Flush handoff watchdog");
    bridge_top dut(
        .clk(clk),.rst_n(rst_n),.cfg_we(cfg_we),.cfg_addr(cfg_addr),
        .cfg_wdata(cfg_wdata),.cfg_rdata(cfg_rdata),
        .uart_rxd(1'b1),.uart_txd(txd),.spi_s_sclk(sclk),
        .spi_s_mosi(mosi),.spi_s_cs_n(cs_n),.spi_m_miso(1'b0),
        .i2c_s_scl_i(1'b1),.i2c_s_sda_i(1'b1),.i2c_m_sda_i(1'b1)
    );
    `include "unit_checks.svh"

    task automatic write_config(input logic [2:0] addr, input logic [15:0] data);
        @(negedge clk);
        cfg_addr=addr; cfg_wdata=data; cfg_we=1;
        @(negedge clk);
        cfg_we=0;
    endtask

    task automatic send_spi(input logic [7:0] data);
        @(negedge clk);
        cs_n=0;
        repeat (6) @(negedge clk);
        for (int i=7;i>=0;i--) begin
            mosi=data[i];
            repeat (6) @(negedge clk);
            sclk=1;
            repeat (6) @(negedge clk);
            sclk=0;
        end
        repeat (6) @(negedge clk);
        cs_n=1;
    endtask

    initial begin
        logic [7:0] decoded;
        repeat (4) @(negedge clk);
        rst_n=1;
        repeat (2) @(negedge clk);
        write_config(0,1);
        write_config(1,8);
        fork
            send_spi(8'h96);
            begin
                // Observe the handoff solely to schedule a legal host write.
                @(posedge dut.src_valid);
                write_config(6,2);
                cfg_addr=7;
                #1;
                check(cfg_rdata[11:8]==0 && cfg_rdata[1], "flush overrides same-edge ingress write");
            end
        join
        repeat (100) @(negedge clk);
        check(uart_starts==0 && txd, "flushed byte never reached UART");
        fork
            send_spi(8'h69);
            begin
                @(negedge txd);
                #40;
                check(!txd,"recovery start bit");
                for(int i=0;i<8;i++) begin
                    #80;
                    decoded[i]=txd;
                end
                #80;
                check(txd && decoded==8'h69,"recovery byte and stop bit");
            end
        join
        result("tb_flush_handoff");
    end
endmodule
