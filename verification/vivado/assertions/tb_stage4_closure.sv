`timescale 1ns/1ps
module tb_stage4_closure;
    bit clk,rst_n,rx=1;
    bit cs=1,sclk,mosi,cpol,cpha;
    logic [7:0] serial_out,spi_out;
    wire valid,frame_error,spi_valid,abort,miso;
    int uart_samples=0,uart_errors=0,spi_samples=0,spi_aborts=0;
    logic [7:0] uart_observed,spi_observed;
    always #5 clk=~clk;
    uart_rx uart(.clk(clk),.rst_n(rst_n),.baud_div(16'd16),.rx(rx),
        .rx_data(serial_out),.rx_valid(valid),.frame_err(frame_error),.rx_active());
    spi_slave spi(.clk(clk),.rst_n(rst_n),.cpol(cpol),.cpha(cpha),.sclk(sclk),
        .mosi(mosi),.cs_n(cs),.miso(miso),.tx_data(8'h96),.rx_data(spi_out),.rx_valid(spi_valid),
        .abort(abort),.rx_active());
    `include "unit_checks.svh"
    always @(negedge clk) if(rst_n) begin
        if(valid) begin uart_samples++;uart_observed=serial_out;end
        if(frame_error) uart_errors++;
        if(spi_valid) begin spi_samples++;spi_observed=spi_out;end
        if(abort) spi_aborts++;
    end
    task automatic uart_symbol(input logic [7:0] value,input bit stop_bit);
        rx=0;#160;
        for(int n=0;n<8;n++) begin rx=value[n];#160;end
        rx=stop_bit;
        if(stop_bit) #160; else #125;
        rx=1;
    endtask
    task automatic spi_symbol(input int bits,half_period,input byte unsigned value);
        logic [7:0] reply=0;
        cs=0;#(half_period+12);
        for(int i=7;i>=8-bits;i--) begin
            if(!cpha) mosi=value[i];
            #(half_period);sclk=!cpol;
            if(cpha) mosi=value[i];else reply[i]=miso;
            #(half_period);sclk=cpol;
            if(cpha) reply[i]=miso;
        end
        #(half_period+12);cs=1;#50;
        if(bits==8) check(reply===8'h96,"external MOSI sample and MISO reply");
    endtask
    initial begin
        repeat(3) @(negedge clk); rst_n=1;
        for(int offset=1;offset<10;offset++) begin
            int prev_uart,prev_err;
            prev_uart=uart_samples;prev_err=uart_errors;
            @(negedge clk);#(offset);rx=0;#(10+offset*3);rx=1;#220;
            check(uart_samples==prev_uart && uart_errors==prev_err,"false starts across sampling phases");
            uart_symbol(8'h81,1);uart_symbol(8'h5a,1);#50;
            check(uart_samples==prev_uart+2 && uart_observed===8'h5a,"adjacent UART frames");
            uart_symbol(8'ha5,0);#250;
            check(uart_errors==prev_err+1 && uart_samples==prev_uart+2,"bad stop rejected");
        end
        for(int mode=0;mode<4;mode++) begin
            int prev_abort,prev_rx;
            cpol=mode[0];cpha=mode[1];sclk=cpol;#80;
            prev_abort=spi_aborts;prev_rx=spi_samples;
            for(int n=1;n<8;n++) begin
                @(negedge clk);#(n+1);
                spi_symbol(n,43+n,8'hfb);
                check(spi_samples==prev_rx && spi_aborts==prev_abort+n,"partial phase/length abort");
            end
            spi_symbol(8,54,8'hc3);
            check(spi_samples==prev_rx+1 && spi_observed===8'hc3,"SPI recovery");
        end
        for(int phase=0;phase<3;phase++) begin
            int previous;
            previous=uart_samples;
            rx=0;#(30+phase*500);rst_n=0;rx=1;#40;rst_n=1;#200;
            check(uart_samples==previous && !valid && !frame_error,"reset at UART start/data");
            uart_symbol(8'hca,1);#50;
            check(uart_samples==previous+1 && uart_observed===8'hca,"UART reset recovery");
        end
        result("tb_stage4_closure");
    end
    initial #200000 $fatal(1,"closure timeout");
endmodule
