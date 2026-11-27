`timescale 1ns/1ps

module tb_i2c_slave;
    bit clk,rst_n,ready=1,drive_scl,drive_sda;
    tri1 scl,sda;
    wire sda_o,valid,hit,nack,busy;
    wire [7:0] data;
    int hits,received,nacks;
    logic [7:0] last;
    assign scl=drive_scl ? 1'b0 : 1'bz;
    assign sda=drive_sda ? 1'b0 : 1'bz;
    assign sda=sda_o ? 1'bz : 1'b0;
    i2c_slave dut(.clk(clk),.rst_n(rst_n),.own_addr(7'h42),.rx_ready(ready),.scl_i(scl),.sda_i(sda),
        .sda_o(sda_o),.rx_data(data),.rx_valid(valid),.addr_hit(hit),.nack_sent(nack),.busy(busy));
    always #5 clk=~clk;
    `include "unit_checks.svh"
    initial #100000 $fatal(1,"I2C slave watchdog");
    always @(negedge clk) begin
        if(valid) begin received++;last=data;end
        if(hit) hits++;
        if(nack) nacks++;
    end
    task automatic send(input logic [7:0] value,input bit expect_nack,input int q);
        for(int i=7;i>=0;i--) begin
            drive_sda=!value[i]; #(q);
            drive_scl=0; #(2*q);drive_scl=1; #(q);
        end
        drive_sda=0; #(q);drive_scl=0;#(q);
        check(sda===expect_nack,"resolved I2C ACK");
        #(q);drive_scl=1;#(q);
    endtask
    task automatic transfer(input logic [7:0] address,value,input bit addr_nack,data_nack,input int q,phase);
        int prior;
        prior=received;
        @(negedge clk);#(phase);drive_sda=1;#(q);
        drive_scl=1;#(q);check(busy,"I2C slave observed START");
        send(address,addr_nack,q);
        if(!addr_nack) send(value,data_nack,q);
        drive_sda=1;#(q);drive_scl=0;#(q);drive_sda=0;#(2*q);
        check(!busy && sda_o && sda && scl,"I2C STOP and release");
        if (!addr_nack && !data_nack) check(received==prior+1 && last===value,"slave delivered one byte");
        else check(received==prior,"NACK prevented receive valid");
    endtask
    initial begin
        repeat(3) @(negedge clk);check(!busy && sda && scl,"idle release");rst_n=1;
        transfer(8'h84,'ha5,0,0,40,1);transfer(8'h84,'h5a,0,0,80,8);
        transfer(8'h86,'h33,1,0,31,3);transfer(8'h85,'h33,1,0,41,7);
        ready=0;transfer(8'h84,'h3c,0,1,40,4);
        check(hits==3 && received==2 && nacks==1,"address/data pulse totals");
        drive_sda=1;#60;check(busy,"active before reset");
        rst_n=0;drive_sda=0;#1;check(!busy && sda_o && !valid,"reset releases bus");
        result("tb_i2c_slave");
    end
endmodule
