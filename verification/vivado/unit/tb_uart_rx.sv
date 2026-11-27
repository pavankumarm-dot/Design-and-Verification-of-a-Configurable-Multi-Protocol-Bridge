`timescale 1ns/1ps

module tb_uart_rx;
    bit clk,rst_n,rx=1;
    logic [15:0] divider=16;
    wire [7:0] data;
    wire valid,err;
    int received,errors;
    logic [7:0] last;
    uart_rx dut(.clk(clk),.rst_n(rst_n),.baud_div(divider),.rx(rx),.rx_data(data),.rx_valid(valid),.frame_err(err),.rx_active());
    always #5 clk=~clk;
    `include "unit_checks.svh"
    always @(negedge clk) begin
        if(valid) begin received++; last=data; end
        if(err) errors++;
    end
    initial #8000000 $fatal(1,"UART RX watchdog");
    task automatic frame(input logic [7:0] value,input int width,input bit stop);
        rx=0; #(width);
        for(int i=0;i<8;i++) begin rx=value[i]; #(width); end
        rx=stop; #(width);
        rx=1;
    endtask
    task automatic trial(input logic [7:0] value,input int d,width,phase);
        int old;
        old=received;
        @(negedge clk); divider=d; #(phase);
        frame(value,width,1);
        #40;
        check(received==old+1 && last===value && errors==0,"UART RX data and one valid");
        $display("UART_RX divider=%0d stimulus_ns=%0d phase_ns=%0d",d,width,phase);
    endtask
    initial begin
        repeat(3) @(negedge clk); check(!valid && !err && data==0,"reset outputs"); rst_n=1;
        #17; rx=0; #9; rx=1; #210;
        check(received==0 && errors==0,"false start rejected");
        trial('h00,4,40,2); trial('hff,4,40,7); trial('haa,16,157,2);
        trial('h55,16,163,7); trial('ha5,31,310,4); trial('h5a,65535,655350,6);
        @(negedge clk);divider=16;#3;
        frame('h01,160,1);frame('h80,160,1);#40;
        check(received==8 && last=='h80,"adjacent frames");
        frame('h55,160,0);#40;
        check(received==8 && errors==1,"invalid stop produces error and no valid");
        rx=0; #200; rst_n=0; rx=1; #1; check(!valid && !err,"reset mid-frame");
        #40;rst_n=1;#200;check(received==8,"aborted frame not delivered");
        result("tb_uart_rx");
    end
endmodule
