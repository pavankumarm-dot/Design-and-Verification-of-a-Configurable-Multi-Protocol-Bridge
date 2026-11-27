`timescale 1ns/1ps

module tb_fifo;
    bit clk,rst_n,flush,wr_en,rd_en;
    logic [7:0] wr_data;
    wire [7:0] rd_data;
    wire empty,full,overflow,underflow;
    wire [3:0] count;
    logic [7:0] expected[$];
    bit [31:0] rng=32'h8340a2eb;
    fifo dut(.*);
    always #5 clk=~clk;
    `include "unit_checks.svh"
    task automatic flags;
        check(count==expected.size() && empty==(expected.size()==0) && full==(expected.size()==8),"FIFO occupancy");
        if(expected.size()!=0) check(rd_data===expected[0],"FIFO FWFT order");
    endtask
    task automatic cycle(input bit w,r,f,input logic [7:0] value);
        int occupancy;
        logic [7:0] discarded;
        occupancy=expected.size();
        wr_en=w;rd_en=r;flush=f;wr_data=value;#1;
        flags();
        check(overflow==(!f&&w&&occupancy==8) && underflow==(!f&&r&&occupancy==0),"FIFO boundary pulses");
        @(negedge clk);
        if(f) expected.delete();
        else begin
            if(r && occupancy!=0) discarded=expected.pop_front();
            if(w && occupancy!=8) expected.push_back(value);
        end
        flags();
    endtask
    initial begin
        repeat(2) @(negedge clk);flags();rst_n=1;
        repeat(3) begin
            cycle(0,1,0,0);cycle(1,1,0,8'h99);
            for(int i=1;i<8;i++) cycle(1,0,0,8'(i));
            cycle(1,0,0,0);cycle(1,1,0,0);cycle(1,1,0,8'hff);
            repeat(8) cycle(0,1,0,0);
        end
        repeat(512) begin
            rng=rng^(rng<<13);rng=rng^(rng>>17);rng=rng^(rng<<5);
            cycle(rng[8],rng[9],&rng[16:12],rng[7:0]);
        end
        cycle(1,1,1,0);cycle(1,0,0,8'ha5);
        rst_n=0;expected.delete();#1;flags();
        result("tb_fifo");
    end
endmodule
