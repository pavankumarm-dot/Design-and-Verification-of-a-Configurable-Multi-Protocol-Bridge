`timescale 1ns/1ps
module tb_completion_checker;
    bit clk, rst_n, start, complete, spi_needs_alignment, addr_nack;
    logic [2:0] route=0, engine_done=0;
    logic [15:0] baud_div=4,spi_div=4,i2c_div=4;
    string trial="positive";
    always #5 clk=~clk;
    bridge_completion_checker guard(.*);

    task automatic begin_transaction(input int m,d,input bit align=0,nack=0);
        @(negedge clk);
        route=3'(m);baud_div=16'(d);spi_div=16'(d);i2c_div=16'(d);
        spi_needs_alignment=align;addr_nack=0;start=1;
        @(negedge clk);
        start=0;addr_nack=nack;
    endtask

    task automatic respond(input int clocks,input logic [2:0] owner);
        repeat(clocks-2) @(negedge clk);
        engine_done=owner;
        @(negedge clk);engine_done=0;complete=1;
        @(negedge clk);complete=0;
    endtask

    initial begin
        if($value$plusargs("TRIAL=%s",trial)) begin end
        repeat(3) @(negedge clk);rst_n=1;
        case(trial)
            "positive":begin
                begin_transaction(1,4);respond(41,1);
                begin_transaction(3,16);respond(162,1);
                begin_transaction(0,13,1);respond(237,2);
                begin_transaction(5,8);respond(146,2);
                begin_transaction(2,4,0,1);respond(178,4);
                begin_transaction(4,19);respond(1522,4);
                begin_transaction(0,4);
                repeat(10) @(negedge clk);rst_n=0;
                repeat(4) @(negedge clk);rst_n=1;
                repeat(100) @(negedge clk);
                begin_transaction(1,4);respond(42,1);
            end
            "late":begin begin_transaction(1,4);respond(43,1);end
            "missing":begin begin_transaction(1,4);repeat(44) @(negedge clk);end
            "duplicate":begin
                begin_transaction(1,4);respond(42,1);
                complete=1;@(negedge clk);complete=0;
            end
            "wrong":begin begin_transaction(1,4);respond(42,2);end
            "overlap":begin begin_transaction(1,4);start=1;@(negedge clk);start=0;respond(41,1);end
            default:$fatal(1,"invalid trial");
        endcase
        $display("CONTROL_END %s",trial);
        $finish;
    end
endmodule
