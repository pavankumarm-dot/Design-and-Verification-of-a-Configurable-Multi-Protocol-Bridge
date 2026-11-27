`timescale 1ns/1ps

module tb_uart_tx;
    bit clk,rst_n,start;
    logic [15:0] divider=16;
    logic [7:0] data;
    wire tx,busy,done;
    uart_tx dut(.clk(clk),.rst_n(rst_n),.baud_div(divider),.tx_start(start),.tx_data(data),.tx(tx),.busy(busy),.tx_done(done));
    always #5 clk=~clk;
    `include "unit_checks.svh"
    initial #8000000 $fatal(1,"UART TX watchdog");
    task automatic frame(input logic [7:0] value,input int d);
        logic [9:0] frame_bits;
        time started;
        frame_bits={1'b1,value,1'b0};
        @(negedge clk); divider=d;data=value;start=1;
        @(posedge clk); started=$time; #1; start=0;
        for(int bitnum=0;bitnum<10;bitnum++) begin
            check(tx===frame_bits[bitnum] && busy && !done,"UART TX bit boundary");
            repeat(d) @(negedge clk);
            check(tx===frame_bits[bitnum],"UART TX bit held for programmed period");
            @(posedge clk); #1;
        end
        check(tx && !busy && done && $time-started-1==100*d,"UART TX completes at ten bit periods");
        $display("UART_TX divider=%0d clocks=%0d",d,($time-started-1)/10);
    endtask
    initial begin
        repeat(2) @(negedge clk); check(tx && !busy && !done,"reset idle"); rst_n=1;
        frame('h00,4);frame('hff,16);frame('haa,31);frame('h55,65535);
        frame('ha5,16);frame('h5a,16);frame('h01,4);frame('h80,4);
        @(negedge clk); check(done,"done held for one cycle");
        @(negedge clk); check(!done,"done cleared next cycle");
        start=1; @(negedge clk);start=0;check(busy,"active before reset");
        #2;rst_n=0;#1;check(tx && !busy && !done,"active reset");
        result("tb_uart_tx");
    end
endmodule
