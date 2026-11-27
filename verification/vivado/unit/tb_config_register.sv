`timescale 1ns/1ps

module tb_config_register;
    bit clk,rst_n,cfg_we,lock;
    logic [2:0] cfg_addr;
    logic [15:0] cfg_wdata;
    wire [15:0] cfg_rdata;
    wire mode_wr,mode_err,cfg_rej,clr_status,fifo_flush;
    config_register dut(.clk(clk),.rst_n(rst_n),.cfg_we(cfg_we),.cfg_addr(cfg_addr),
        .cfg_wdata(cfg_wdata),.cfg_rdata(cfg_rdata),.lock(lock),.status_in(16'h12a5),
        .mode_wr(mode_wr),.mode_err(mode_err),.cfg_rej(cfg_rej),.clr_status(clr_status),.fifo_flush(fifo_flush));
    always #5 clk=~clk;
    `include "unit_checks.svh"
    logic [15:0] model[8]='{0,16,0,8,'h42,8,0,'h12a5};
    task automatic read_all;
        for(int i=0;i<8;i++) begin cfg_addr=3'(i);#1;check(cfg_rdata===model[i],"register readback");end
        @(negedge clk);
    endtask
    task automatic wr(input int addr,input logic [15:0] value,input bit rej,mode_ok,mode_bad,clear,flush,input logic [15:0] readback);
        cfg_addr=3'(addr);cfg_wdata=value;cfg_we=1;#1;
        check({cfg_rej,mode_wr,mode_err,clr_status,fifo_flush}==={rej,mode_ok,mode_bad,clear,flush},"write command decode");
        @(negedge clk);cfg_we=0;
        model[addr]=readback;
        read_all();
    endtask
    initial begin
        repeat(2) @(negedge clk);read_all();rst_n=1;
        for(int d=1;d<=5;d+=2) begin
            wr(d,3,1,0,0,0,0,model[d]);
            wr(d,4,0,0,0,0,0,4);
            wr(d,65535,0,0,0,0,0,65535);
        end
        for(int s=0;s<4;s++) wr(2,16'(s),0,0,0,0,0,16'(s));
        wr(4,16'hffad,0,0,0,0,0,16'h002d);
        wr(0,5,0,1,0,0,1,5);wr(0,6,0,1,1,0,1,6);wr(0,7,0,1,1,0,1,7);
        lock=1;for(int a=0;a<6;a++) wr(a,16'hffff,1,0,0,0,0,model[a]);
        wr(7,0,1,0,0,0,0,'h12a5);
        wr(6,1,0,0,0,1,0,0);wr(6,2,0,0,0,0,1,0);wr(6,3,0,0,0,1,1,0);
        result("tb_config_register");
    end
endmodule
