`timescale 1ns/1ps
module tb_config_lock;
    bit clk, rst_n, cfg_we, spi_s_sclk, spi_s_mosi;
    bit [2:0] cfg_addr;
    bit [15:0] cfg_wdata;
    wire [15:0] cfg_rdata;
    bit uart_rxd=1, spi_s_cs_n=1, i2c_s_scl_i=1, i2c_s_sda_i=1;
    int checks, failures, sink_bits;
    logic [7:0] sink_byte;
    wire spi_m_cs_n, spi_m_sclk, spi_m_mosi;
    always @(negedge spi_m_cs_n) begin sink_bits=0; sink_byte=0; end
    always @(posedge spi_m_sclk) if (!spi_m_cs_n) begin
        sink_bits++;
        sink_byte={sink_byte[6:0],spi_m_mosi};
    end
    bridge_top dut(.clk(clk),.rst_n(rst_n),.cfg_we(cfg_we),.cfg_addr(cfg_addr),
        .cfg_wdata(cfg_wdata),.cfg_rdata(cfg_rdata),.uart_rxd(uart_rxd),
        .spi_s_sclk(spi_s_sclk),.spi_s_mosi(spi_s_mosi),.spi_s_cs_n(spi_s_cs_n),
        .spi_m_sclk(spi_m_sclk),.spi_m_mosi(spi_m_mosi),.spi_m_cs_n(spi_m_cs_n),.spi_m_miso(1'b0),.i2c_m_sda_i(1'b1),.i2c_s_scl_i(i2c_s_scl_i),.i2c_s_sda_i(i2c_s_sda_i));
    always #5 clk=~clk;
    initial #2000000 $fatal(1,"lock watchdog");

    task check(input bit ok,input string label);
        checks++;
        if (!ok) begin failures++; $display("LOCK_FAIL %s",label); end
    endtask
    task write_cfg(input bit [2:0] a,input bit [15:0] value,old_value,input bit reject,input string label);
        cfg_addr=a; cfg_wdata=value; cfg_we=1;
        #1;
        check(dut.cfg_rej===reject,{label," decode"});
        @(negedge clk); cfg_we=0;
        #1;
        check(cfg_rdata===(reject ? old_value : value),{label," readback"});
        if (reject) begin
            cfg_addr=7; #1;
            check(cfg_rdata[4]===1'b1,{label," sticky"});
        end
    endtask
    task reset_bridge;
        @(negedge clk); rst_n=0; uart_rxd=1; spi_s_cs_n=1; i2c_s_sda_i=1;
        repeat(4) @(negedge clk);
        rst_n=1;
        repeat(4) @(negedge clk);
    endtask
    task send_uart(input bit [7:0] data);
        uart_rxd=0; repeat(16) @(negedge clk);
        for(int i=0;i<8;i++) begin uart_rxd=data[i]; repeat(16) @(negedge clk); end
        uart_rxd=1; repeat(16) @(negedge clk);
    endtask
    initial begin
        reset_bridge();
        uart_rxd=0; repeat(5) @(negedge clk);
        write_cfg(1,32,16,1,"UART ingress");

        reset_bridge();
        write_cfg(0,1,0,0,"select SPI");
        spi_s_cs_n=0; repeat(5) @(negedge clk);
        write_cfg(2,3,0,1,"SPI ingress");

        reset_bridge();
        write_cfg(0,3,0,0,"select I2C");
        i2c_s_sda_i=0; repeat(5) @(negedge clk);
        write_cfg(4,'h43,'h42,1,"I2C ingress");

        reset_bridge();
        spi_s_cs_n=0; i2c_s_sda_i=0; repeat(5) @(negedge clk);
        write_cfg(1,20,16,0,"unselected ingress");
        write_cfg(1,16,20,0,"restore baud");
        spi_s_cs_n=1; i2c_s_sda_i=1;
        fork
            send_uart(8'ha5);
            begin
                while(!dut.src_valid) @(negedge clk);
                write_cfg(1,32,16,1,"RX handoff");
                check(dut.fifo_count==1,"handoff preserved");
                write_cfg(0,6,0,1,"pending FIFO");
                check(dut.fifo_count==1,"pending byte preserved");
                if (dut.fifo_empty) reset_bridge();
                else begin
                    while(!dut.sink_start) @(negedge clk);
                    write_cfg(0,6,0,1,"controller START");
                    write_cfg(0,6,0,1,"controller WAIT");
                    while(!dut.sink_done) @(negedge clk);
                    write_cfg(0,6,0,1,"completion still in WAIT");
                    check(dut.xfer_done && sink_bits==8 && sink_byte==8'ha5,"preserved byte on SPI pins");
                    write_cfg(0,6,0,0,"completion idle");
                    check(dut.mode==6 && !dut.mode_valid && dut.status[3],"invalid mode 6");
                    write_cfg(0,7,6,0,"invalid mode 7");
                    check(dut.mode==7 && !dut.mode_valid && dut.status[3],"invalid mode 7 disabled");
                end
            end
        join
        reset_bridge();
        write_cfg(3,1000,8,0,"reset recovery");
        repeat(9) send_uart(8'h5a);
        check(dut.fifo_full,"FIFO full reached");
        write_cfg(0,6,0,1,"full FIFO");
        check(dut.fifo_full,"full FIFO preserved");
        $display("UNIT_RESULT tb_config_lock checks=%0d failures=%0d",checks,failures);
        $finish;
    end
endmodule
