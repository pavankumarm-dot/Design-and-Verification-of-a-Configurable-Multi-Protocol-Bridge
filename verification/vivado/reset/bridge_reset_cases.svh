    int reset_state_samples, reset_release_checks;
    bit reset_asserted;

    always @(negedge rst_n) begin
        reset_asserted = 1;
        #1ps;
        check(dut.internal_rst_n === 1'b0, "asynchronous integrated assertion");
    end

    always @(posedge rst_n) begin
        @(posedge clk); #1ps;
        check(dut.internal_rst_n === 1'b0, "held through first edge");
        @(posedge clk); #1ps;
        check(dut.internal_rst_n === 1'b1, "released on second edge");
        reset_release_checks++;
    end

    always @(negedge clk) if (reset_asserted && dut.internal_rst_n === 1'b0) begin
        reset_state_samples++;
        check({dut.u_fifo.rd_ptr, dut.u_fifo.wr_ptr, dut.fifo_count} === 12'b0,
            "reset FIFO pointers and count");
        check({dut.sink_start, dut.src_valid, dut.xfer_done, dut.fifo_rd} === 4'b0,
            "no transfer or completion while reset");
        check(dut.status === 16'h0002, "reset status and sticky errors");
        check({dut.mode, dut.baud_div, dut.spi_clk_div, dut.i2c_clk_div,
               dut.i2c_addr, dut.cpha, dut.cpol} === {3'd0, 16'd16, 16'd8, 16'd8, 7'h42, 2'd0},
            "effective reset holds configuration defaults");
    end

    task automatic finish_reset_case(input string label, input int route,
                                     input int prior_checks);
        int before_delivery;
        before_delivery = delivered;
        drain();
        #500;
        check(delivered == before_delivery && unexpected == 0 && !busy,
            "interrupted transfer stays cancelled");
        setup(route);
        send(byte'(8'h90 + route));
        drain();
        check(delivered == before_delivery + 1 && unexpected == 0,
            "one decoded recovery delivery");
        $display("RESET_CASE,%s,%0d,%0d,%0d", label, route, checks-prior_checks, failures);
    endtask

    task automatic reset_extended();
        int prior_checks;
        string label;
        bit unused_ack;

        for (int index=0; index<20; index++) begin
            prior_checks=checks;
            case (index)
                0: begin
                    label="idle_fifo_empty";
                    check(dut.fifo_empty && !busy, "activate idle and FIFO empty");
                    reset_bridge();
                end
                1,2: begin
                    label=index==1 ? "uart_start_bit" : "uart_data_bit";
                    setup(0);
                    uart_rxd=0;
                    wait (dut.u_urx.state==index);
                    if (index==2) begin
                        #115;
                        uart_rxd=1;
                        #80;
                    end
                    check(dut.u_urx.state==index, "activate UART receive state");
                    attempted++; ingress_aborted++;
                    reset_bridge();
                end
                3: begin
                    label="spi_partial_reception";
                    setup(1);
                    @(negedge clk);
                    spi_s_cs_n=0;
                    #80; spi_s_sclk=1;
                    #80;
                    check(dut.u_ss.bit_cnt==1 && dut.spi_rx_active, "activate partial SPI ingress");
                    attempted++; ingress_aborted++;
                    reset_bridge();
                end
                4,5,6: begin
                    setup(3);
                    label=index==4 ? "i2c_slave_address" :
                          index==5 ? "i2c_slave_data" : "i2c_slave_address_ack";
                    fork : slave_stimulus
                        begin
                            source_sda_low=1; #60;
                            source_scl_low=1; #60;
                            i2c_byte({7'h42, 1'b0},60,unused_ack);
                            if (index==5) begin
                                source_sda_low=0; #60;
                                source_scl_low=0; #120;
                                source_scl_low=1;
                            end
                        end
                        begin
                            case (index)
                                4: wait (dut.u_is.state==1 && dut.u_is.bit_cnt==1);
                                5: wait (dut.u_is.state==4 && dut.u_is.bit_cnt==1);
                                6: wait (dut.u_is.state==3 && !i2c_s_sda_o);
                            endcase
                        end
                    join_any
                    check(index==4 ? dut.u_is.state==1 && dut.u_is.bit_cnt==1 :
                          index==5 ? dut.u_is.state==4 && dut.u_is.bit_cnt==1 :
                                     dut.u_is.state==3 && !i2c_s_sda_o,
                          "activate I2C slave phase before reset");
                    disable slave_stimulus;
                    attempted++; ingress_aborted++;
                    reset_bridge();
                end
                7,8: begin
                    label=index==7 ? "uart_tx_active" : "spi_master_active";
                    setup(index==7 ? 1 : 0, 16, 80);
                    send(8'h52);
                    if (index==7) wait (dut.uart_busy && !uart_txd);
                    else wait (dut.spi_busy && !spi_m_cs_n);
                    check(index==7 ? dut.uart_busy : dut.spi_busy, "activate destination");
                    reset_bridge();
                end
                9,10,11,12,13: begin
                    label=index==9 ? "i2c_master_address" :
                          index==10 ? "i2c_master_data" :
                          index==11 ? "i2c_master_address_ack" :
                          index==12 ? "i2c_master_address_nack" : "i2c_master_data_nack";
                    setup(2,16,8,24);
                    if (index==12) target_outcome=1;
                    if (index==13) target_outcome=2;
                    send(8'h55,1,target_outcome);
                    case (index)
                        9: wait (dut.u_im.state==2 && mscl);
                        10: wait (dut.u_im.state==4 && mscl);
                        11: wait (dut.u_im.state==3 && mscl && !msda);
                        12: wait (dut.u_im.state==3 && dut.i2c_nack_a);
                        13: wait (dut.u_im.state==5 && dut.i2c_nack_d);
                    endcase
                    check(dut.i2c_busy && dut.u_im.state!=0, "activate I2C master phase");
                    reset_bridge();
                end
                14,15: begin
                    label=index==14 ? "fifo_partial" : "fifo_full";
                    setup(0,4,400);
                    for (int j=0; j<(index==14 ? 5 : 9); j++) send(byte'(j));
                    #40;
                    check(dut.fifo_count === (index==14 ? 4'd4 : 4'd8),
                          "activate requested FIFO occupancy");
                    reset_bridge();
                end
                16,17: begin
                    label=index==16 ? "source_valid_handoff" : "controller_start";
                    setup(0);
                    fork
                        send(8'h6d);
                        begin
                            if (index==16) wait (dut.src_valid && !dut.fifo_rd);
                            else wait (dut.u_ctl.state==1 && dut.sink_start);
                            check(index==16 ? dut.src_valid : dut.sink_start,
                                  "activate inter-engine handoff");
                            reset_bridge(index==16);
                        end
                    join
                end
                18: begin
                    label="configuration_access";
                    @(negedge clk);
                    cfg_addr=1; cfg_wdata=19; cfg_we=1;
                    @(posedge clk); #1;
                    check(cfg_we && cfg_rdata==19, "activate configuration write");
                    reset_bridge();
                end
                19: begin
                    label="sticky_error_invalid_mode";
                    write_cfg(0,6);
                    status_check(8,8);
                    check(!dut.mode_valid && dut.status[3], "activate sticky flag and invalid mode");
                    reset_bridge();
                end
            endcase
            finish_reset_case(label,index%6,prior_checks);
        end
        check(reset_release_checks==21 && reset_state_samples>100, "reset check activation");
        $display("RESET_INTEGRATION_ACTIVATION,%0d,%0d",reset_release_checks,reset_state_samples);
    endtask
