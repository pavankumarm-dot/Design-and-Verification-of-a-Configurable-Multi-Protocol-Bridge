`timescale 1ns/1ps

module tb_spi_slave;
    bit clk,rst_n,cpol,cpha,sclk,mosi,cs_n=1;
    wire miso,valid,abort;
    wire [7:0] data;
    int received,aborted;
    logic [7:0] last;
    spi_slave dut(.clk(clk),.rst_n(rst_n),.cpol(cpol),.cpha(cpha),.sclk(sclk),
        .mosi(mosi),.cs_n(cs_n),.miso(miso),.tx_data(8'h96),.rx_data(data),.rx_valid(valid),.abort(abort),.rx_active());
    always #5 clk=~clk;
    `include "unit_checks.svh"
    initial #100000 $fatal(1,"SPI slave watchdog");
    always @(negedge clk) begin
        if(valid) begin received++;last=data;end
        if(abort) aborted++;
    end
    task automatic transfer(input bit p,h,input int half_ns,phase,bits,input logic [7:0] value);
        logic [7:0] answer;
        @(negedge clk);cpol=p;cpha=h;sclk=p;
        #(50+phase);cs_n=0;#(half_ns);
        for(int i=7;i>=8-bits;i--) begin
            if(!h) mosi=value[i];
            #(half_ns);sclk=!p;
            if(h) mosi=value[i];
            else answer[i]=miso;
            #(half_ns);sclk=p;
            if(h) answer[i]=miso;
        end
        #(half_ns);cs_n=1;#60;
        if(bits==8) check(last===value && answer===8'h96,"SPI slave RX and reply");
    endtask
    initial begin
        repeat(3) @(negedge clk);check(!valid && !abort && !miso,"slave reset");rst_n=1;
        transfer(0,0,40,1,8,'ha5); transfer(0,1,60,4,8,'h01);
        transfer(1,0,41,8,8,'h80); transfer(1,1,80,3,8,'h5a);
        check(received==4 && aborted==0,"one rx_valid per byte");
        transfer(1,1,60,6,3,'hff);check(received==4 && aborted==1,"partial CS abort");
        cs_n=0;#50;rst_n=0;cs_n=1;#60;
        check(!valid && !abort && !miso,"reset while selected");
        result("tb_spi_slave");
    end
endmodule
