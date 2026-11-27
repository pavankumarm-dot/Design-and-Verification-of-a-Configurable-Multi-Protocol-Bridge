`timescale 1ns/1ps

module tb_spi_master;
    bit clk,rst_n,start,cpol,cpha,miso;
    logic [15:0] divider=8;
    logic [7:0] tx_data;
    wire [7:0] rx_data;
    wire sclk,mosi,cs_n,busy,done;
    time last_sclk_change;
    spi_master dut(.clk(clk),.rst_n(rst_n),.clk_div(divider),.cpol(cpol),.cpha(cpha),
        .start(start),.tx_data(tx_data),.miso(miso),.sclk(sclk),.mosi(mosi),.cs_n(cs_n),.rx_data(rx_data),.busy(busy),.done(done));
    always #5 clk=~clk;
    always @(sclk) last_sclk_change=$time;
    `include "unit_checks.svh"
    initial #14000000 $fatal(1,"SPI master watchdog");
    task automatic transfer(input bit p,h,input int d,input logic [7:0] out_byte,in_byte);
        time selected_at, last_at, edge_at;
        int index;
        @(negedge clk);
        cpol=p;cpha=h;divider=d;tx_data=out_byte;miso=in_byte[7];start=1;
        fork
            begin @(negedge cs_n); selected_at=$time; #1;
                check(sclk===p && busy && !done && last_sclk_change<selected_at,"SCLK idle at selection");
                if(!h) check(mosi===out_byte[7],"CPHA0 preload");
                last_at=selected_at;
                index=7;
                for(int e=0;e<16;e++) begin
                    @(sclk);edge_at=$time;#1;
                    check(!cs_n && busy && !done && sclk===(e[0]?p:!p),"selected clock edge");
                    check(edge_at-last_at==((e==0?2:1)*d*10),"half-period and setup");
                    if(e[0]===h) begin
                        check(mosi===out_byte[index],"MOSI sampled bit");
                        index--;
                        if(index>=0) miso=in_byte[index];
                    end
                    last_at=edge_at;
                end
                fork : stop_check
                    begin @(posedge cs_n);edge_at=$time; end
                    begin @(sclk);check(0,"extra selected edge"); end
                join_any
                disable stop_check;
                #1;
                check(edge_at-last_at==d*10 && done && !busy && rx_data===in_byte && sclk===p,"SPI hold and completion");
                $display("SPI_MASTER divider=%0d mode=%0d clocks=%0d",d,{p,h},(edge_at-selected_at)/10);
            end
            begin @(negedge clk);start=0; end
        join
    endtask
    initial begin
        repeat(3) @(negedge clk);check(cs_n && !sclk && !busy && !done,"reset CPOL0");
        cpol=1;#1;check(!sclk && cs_n,"constant reset CPOL1");
        rst_n=1; @(negedge clk);check(sclk && cs_n,"CPOL1 idle recovery");
        transfer(0,0,4,'ha5,'h96);transfer(0,1,8,'h81,'h42);
        transfer(1,0,23,'h3c,'hd3);transfer(1,1,65535,'h5a,'he1);
        transfer(1,1,4,'h33,'hcc);transfer(1,1,4,'hcc,'h33);
        @(negedge clk);cpol=0;@(negedge clk);check(!sclk && cs_n,"idle polarity change");
        start=1;@(negedge clk);start=0;check(!cs_n,"active before reset");
        #1;rst_n=0;#1;check(cs_n && !busy && !sclk && !done,"abort on reset");
        cpol=1;@(negedge clk);rst_n=1;@(negedge clk);
        check(sclk && cs_n,"CPOL1 restored while deselected");
        rst_n=0;#1;check(!sclk && cs_n,"CPOL1 asynchronous reset drives zero");
        result("tb_spi_master");
    end
endmodule
