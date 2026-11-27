`timescale 1ns/1ps
module tb_invariant_checker;
    bit clk,rst_n;
    logic [2:0] route=0,starts=0;
    logic start=0,done=0,source_valid=0,busy=0,sink_busy=0,sink_done=0;
    logic [1:0] state=0;
    logic full=0,empty=1,pop=0,flush=0,overflow=0,underflow=0;
    logic [3:0] count=0,write_pointer=0,read_pointer=0;
    logic cfg_we=0,cfg_rej=0,cfg_lock=0,clear_flags=0;
    logic [2:0] cfg_addr=0;
    logic [15:0] cfg_wdata=0,cfg_rdata=0,status=2,baud_div=16,spi_div=8,i2c_div=8;
    logic [1:0] spi_cfg=0;
    logic [6:0] i2c_addr=7'h42;
    logic [2:0] ingress_active=0;
    logic mode_error=0,rejected_activity=0,uart_error=0,source_error=0,sink_nack=0;
    logic uart_txd=1,uart_valid=0,uart_busy=0;
    logic spi_cs=1,spi_sclk=0,cpol=0,spi_abort=0,spi_valid=0;
    logic scl_release=1,sda_release=1,sda_in=1,i2c_src_en=0,i2c_slave_release=1;
    logic i2c_nack_addr=0,i2c_nack_data=0,i2c_valid=0,i2c_no_capacity=0;
    logic [2:0] i2c_state=0;
    string trial="positive";
    always #5 clk=~clk;
    bridge_invariant_checker monitor(.*);
    initial begin
        if($value$plusargs("TRIAL=%s",trial)) begin end
        repeat(3) @(negedge clk);rst_n=1;
        case(trial)
            "positive":begin
                source_valid=1;cfg_lock=1;
                @(negedge clk);source_valid=0;count=1;empty=0;write_pointer=1;
                @(negedge clk);pop=1;
                @(negedge clk);count=0;empty=1;read_pointer=1;pop=0;cfg_lock=0;state=1;
                @(negedge clk);state=2;
            end
            "multiple":begin start=1;starts=3'b110;end
            "route":begin start=1;starts=3'b100;end
            "range":begin count=9;empty=0;cfg_lock=1;end
            "flags":begin empty=0;cfg_lock=1;end
            "occupancy":begin
                source_valid=1;cfg_lock=1;
                @(negedge clk);source_valid=0;cfg_lock=0;write_pointer=1;
            end
            "mutation":begin
                ingress_active=1;cfg_lock=1;cfg_we=1;cfg_rej=1;cfg_addr=1;cfg_wdata=32;
                @(negedge clk);cfg_we=0;cfg_rej=0;baud_div=32;status[4]=1;
            end
            "sticky":begin
                status[3]=1;cfg_we=1;cfg_addr=6;cfg_wdata=1;clear_flags=1;
                @(negedge clk);cfg_we=0;clear_flags=0;
            end
            "uart":begin uart_error=1;uart_valid=1;end
            "spi":begin spi_cs=0;spi_sclk=1;end
            "i2c":begin i2c_nack_addr=1;i2c_state=4;end
            "unknown":sink_done=1'bx;
            default:$fatal(1,"invalid rule control");
        endcase
        @(negedge clk);
        $display("CONTROL_END %s",trial);
        $finish;
    end
endmodule
