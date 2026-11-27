`timescale 1ns/1ps
module tb_local_sva;
    bit clk,start;
    logic [3:0] value=3;
    int passes=0;
    always #5 clk=~clk;
    property captured;
        logic [3:0] saved;
        @(posedge clk) (start,saved=value) |=> (value==saved);
    endproperty
    a_local: assert property(captured) passes++; else $error("local property failed");
    initial begin #10;start=1;#10;start=0;#20;$display("LOCAL_PASSES=%0d",passes);$finish;end
endmodule
