`timescale 1ns/1ps
module probe_dut(input logic clk, rst_n, a, b, output logic q);
    always @(posedge clk) begin
        if (!rst_n) q <= 0;
        else if (a && b) q <= ~q;
        else q <= 0;
    end
endmodule
module probe_bound(input logic clk,rst_n,a,b,q);
    int passes, rejects, covers;
    a_concurrent: assert property (@(posedge clk) disable iff(!rst_n)
        ($rose(a) && b) |=> ($past(a) && !$isunknown(q) && $onehot({q,!q}) && $onehot0({q,1'b0})))
        passes++; else rejects++;
    a_stable: assert property (@(posedge clk) disable iff(!rst_n)
        ($fell(a) && $stable(b)) |-> !$isunknown(q)) passes++; else rejects++;
    cv: cover property(@(posedge clk) a) covers++;
    final $display("PROBE_ASSERT passes=%0d rejects=%0d cover=%0d",passes,rejects,covers);
endmodule
bind probe_dut probe_bound witness(.*);
module tb_stage4_probe;
    bit clk, rst_n, a, b;
    wire q;
    always #5 clk=~clk;
    probe_dut dut(.*);
    initial begin
        #20; rst_n=1; a=1; b=1;
        #20; a=0;
        #10; assert(q===0) $display("IMMEDIATE_PASS"); else $error("IMMEDIATE_FAIL");
        $finish;
    end
endmodule
