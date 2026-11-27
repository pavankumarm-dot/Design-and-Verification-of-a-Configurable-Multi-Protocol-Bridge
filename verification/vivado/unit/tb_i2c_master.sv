`timescale 1ns/1ps

module tb_i2c_master;
    bit clk,rst_n,start,target_low;
    logic [15:0] divider=8;
    logic [6:0] addr=7'h42;
    logic [7:0] wdata=8'ha5;
    wire scl_o,sda_o,busy,done,nack_addr,nack_data;
    tri1 scl,sda;
    assign scl=scl_o ? 1'bz : 1'b0;
    assign sda=sda_o ? 1'bz : 1'b0;
    assign sda=target_low ? 1'b0 : 1'bz;
    i2c_master dut(.clk(clk),.rst_n(rst_n),.clk_div(divider),.start(start),.addr(addr),
        .wdata(wdata),.scl_o(scl_o),.sda_o(sda_o),.sda_i(sda),.busy(busy),.done(done),.nack_addr(nack_addr),.nack_data(nack_data));
    always #5 clk=~clk;
    `include "unit_checks.svh"
    initial #55000000 $fatal(1,"I2C master watchdog");
    task automatic sample_byte(input logic [7:0] expected,input bit nack,input int d);
        logic [7:0] value;
        time previous;
        for(int i=7;i>=0;i--) begin
            @(posedge scl);
            if(i!=7) check($time-previous==40*d,"I2C SCL period");
            previous=$time;
            #1;value[i]=sda;
            check(busy && !done,"busy during byte");
            @(negedge scl);#1;
        end
        check(value===expected,"I2C wire byte");
        target_low=!nack;
        @(posedge scl);#1;
        check(sda===nack && sda_o,"master releases SDA during ACK");
        @(negedge scl);#1;target_low=0;
    endtask
    task automatic transaction(input int d,input bit na,nd);
        time began;
        @(negedge clk);divider=d;start=1;
        fork
            begin
                @(posedge clk); began=$time; #1;start=0;
                check(busy && !done,"master start accepted");
            end
            begin
                @(negedge sda);check(scl,"START while SCL high");
                sample_byte({addr,1'b0},na,d);
                if(!na) sample_byte(wdata,nd,d);
                @(posedge scl);#1;check(!sda,"STOP preparation");
                fork : stop_probe
                    begin @(posedge sda);check(scl,"STOP while SCL high"); end
                    begin @(negedge scl);check(0,"unexpected byte before STOP");end
                join_any
                disable stop_probe;
                @(posedge done);#1;
                check(!busy && scl && sda && nack_addr===na && nack_data===(nd&&!na),"completion and ACK status");
                check($time-began-1==(na?44:80)*d*10,"master request-to-done clocks");
                $display("I2C_MASTER divider=%0d address_nack=%0b data_nack=%0b clocks=%0d",d,na,nd,(na?44:80)*d);
                @(negedge clk);@(negedge clk);check(!done,"done pulse");
            end
        join
    endtask
    initial begin
        repeat(3) @(negedge clk);check(scl&&sda&&!busy&&!done,"reset release");rst_n=1;
        transaction(4,0,0); transaction(8,1,0);transaction(19,0,1);
        addr=7'h7f;wdata=8'h5a;
        transaction(65535,0,0);
        @(negedge clk);divider=8;start=1;
        @(negedge clk);start=0;@(negedge sda);#1;rst_n=0;#1;
        check(!busy&&!done&&sda_o&&scl_o,"abort releases open-drain bus");
        result("tb_i2c_master");
    end
endmodule
