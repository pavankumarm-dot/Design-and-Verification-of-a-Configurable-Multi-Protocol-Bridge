`timescale 1ns/1ps
module tb_dynamic_sva;
    bit clk, start, done;
    int delay_cycles=2;
    always #5 clk=~clk;
    a_dynamic: assert property (@(posedge clk) start |-> ##delay_cycles done);
    initial begin #10;start=1;#10;start=0;#10;done=1;#30;$finish;end
endmodule
