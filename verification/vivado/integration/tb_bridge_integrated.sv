`timescale 1ns/1ps

module tb_bridge_integrated;
    bit clk,rst_n,cfg_we;
    logic [2:0] cfg_addr;
    logic [15:0] cfg_wdata;
    wire [15:0] cfg_rdata;
    bit uart_rxd=1,spi_s_sclk,spi_s_mosi,spi_s_cs_n=1;
    wire uart_txd,spi_s_miso,spi_m_sclk,spi_m_mosi,spi_m_cs_n;
    wire i2c_m_scl_o,i2c_m_sda_o,i2c_s_sda_o,busy;
    bit source_scl_low,source_sda_low,target_sda_low;
    tri1 sscl,ssda,mscl,msda;
    assign sscl=source_scl_low?1'b0:1'bz;
    assign ssda=source_sda_low?1'b0:1'bz;
    assign ssda=i2c_s_sda_o?1'bz:1'b0;
    assign mscl=i2c_m_scl_o?1'bz:1'b0;
    assign msda=i2c_m_sda_o?1'bz:1'b0;
    assign msda=target_sda_low?1'b0:1'bz;
    bridge_top dut(
        .clk(clk),.rst_n(rst_n),.cfg_addr(cfg_addr),.cfg_we(cfg_we),.cfg_wdata(cfg_wdata),.cfg_rdata(cfg_rdata),
        .uart_rxd(uart_rxd),.uart_txd(uart_txd),
        .spi_s_sclk(spi_s_sclk),.spi_s_mosi(spi_s_mosi),.spi_s_cs_n(spi_s_cs_n),.spi_s_miso(spi_s_miso),
        .spi_m_sclk(spi_m_sclk),.spi_m_mosi(spi_m_mosi),.spi_m_cs_n(spi_m_cs_n),.spi_m_miso(1'b0),
        .i2c_m_scl_o(i2c_m_scl_o),.i2c_m_sda_o(i2c_m_sda_o),.i2c_m_sda_i(msda),
        .i2c_s_scl_i(sscl),.i2c_s_sda_i(ssda),.i2c_s_sda_o(i2c_s_sda_o),.busy(busy));

    typedef struct packed {
        int id,route,outcome,address,baud,spi,i2c;
        byte unsigned payload;
        time launched;
    } expected_t;
    expected_t expected[$];
    int checks,failures,attempted,valid_ingress,accepted,dropped,rejected,flushed,aborted;
    int egress,delivered,nacked,unexpected,missing,capacity_nack,ingress_aborted,handoff_aborted;
    int mode,bdiv=16,sdiv=8,idiv=8,format,address='h42,target_outcome;
    int unsigned seed=1,rng;
    string scenario="smoke";
    bit [255:0] value_seen[6];
    int mode_count[6];
    time sum_latency[6],min_latency[6],max_latency[6];
    bit [8:0] occupancy;
    int maximum_occupancy;
`ifdef STAGE5_PIN_ONLY
    int simultaneous_full, simultaneous_partial;
    int timing_rx_id, timing_pop_id, timing_start_id, timing_done_id;
`else
    wire [3:0] fifo_count=dut.fifo_count;
    int simultaneous_full, simultaneous_partial;
    always @(posedge clk) if(dut.internal_rst_n && dut.src_valid && dut.fifo_rd) begin
        if(fifo_count==8) simultaneous_full++;
        else if(fifo_count>0) simultaneous_partial++;
    end

    // Diagnostic timestamps are independent of the pin-level verdict.
    int timing_rx_id, timing_pop_id, timing_start_id, timing_done_id;
    time timing_rx[1:256], timing_pop[1:256], timing_start[1:256];
    always @(posedge clk) if(dut.internal_rst_n && (scenario=="performance" || scenario=="maximum")) begin
        if(dut.src_valid) begin timing_rx_id++; timing_rx[timing_rx_id]=$time; end
        if(dut.fifo_rd) begin timing_pop_id++; timing_pop[timing_pop_id]=$time; end
        if(dut.sink_start) begin timing_start_id++; timing_start[timing_start_id]=$time; end
        if(dut.xfer_done) begin
            timing_done_id++;
            $display("INTERNAL_TIMING,%0d,%0d,%0d,%0d,%0d",timing_done_id,timing_rx[timing_done_id],
                     timing_pop[timing_done_id],timing_start[timing_done_id],$time);
        end
    end
`endif
    always #5 clk=~clk;
`ifndef STAGE5_PIN_ONLY
    always @(negedge clk) if(dut.internal_rst_n) begin
        if(fifo_count>8) check(0,"FIFO count above eight");
        else occupancy[fifo_count]=1;
        if(fifo_count>maximum_occupancy) maximum_occupancy=fifo_count;
    end
`endif
`ifdef STAGE4C_UNIFIED
    initial #2000000000 $fatal(1,"global unified watchdog");
`else
    initial #400000000 $fatal(1,"global integration watchdog");
`endif
    `include "bridge_models.svh"
    `include "bridge_monitors.svh"
    `ifdef STAGE5_PIN_ONLY
    `include "bridge_pin_boundaries.svh"
    `endif
`ifdef STAGE6BR_RESET_CASES
    `include "bridge_reset_cases.svh"
`endif
    `include "bridge_scenarios.svh"
endmodule
