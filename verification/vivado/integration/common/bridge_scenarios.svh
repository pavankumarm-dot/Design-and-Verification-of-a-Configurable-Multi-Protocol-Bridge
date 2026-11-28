    task automatic reset_bridge(input bit cancel_handoff=0);
        @(negedge clk);#1; rst_n=0;
        if(cancel_handoff) begin
            expected_t cancelled;
            check(expected.size()==1,"single cancellation before FIFO handoff");
            cancelled=expected.pop_front();
            accepted--;
            handoff_aborted++;
        end
        aborted+=expected.size();
        expected.delete();
        uart_rxd=1;spi_s_cs_n=1;spi_s_sclk=0;source_scl_low=0;source_sda_low=0;cfg_we=0;
        mode=0; bdiv=16;sdiv=8;idiv=8;format=0;address='h42;target_outcome=0;
        repeat(4) @(negedge clk);
        check(uart_txd && spi_m_cs_n && !spi_m_sclk && mscl && msda && i2c_s_sda_o,"reset pin levels");
        for(int i=0;i<8;i++) begin
            cfg_addr=3'(i);#1;
            case(i)
                0,2,6:check(cfg_rdata===0,"zero reset register");
                1:check(cfg_rdata===16,"baud reset");
                3,5:check(cfg_rdata===8,"divider reset");
                4:check(cfg_rdata==='h42,"address reset");
                7:check(cfg_rdata===2,"status reset");
            endcase
        end
        @(negedge clk);rst_n=1;
        repeat(5) @(negedge clk);
    endtask

    task automatic status_check(input int mask,value);
        cfg_addr=7;#1;
        check((cfg_rdata & mask)===16'(value),$sformatf("STATUS mask=%04x expected=%04x observed=%04x",mask,value,cfg_rdata));
`ifdef STAGE5_PIN_ONLY
        $display("PIN_STATUS,%04x,%04x,%04x",16'(mask),16'(value),cfg_rdata & 16'(mask));
`endif
    endtask

    function automatic int address_at(input int index);
        case(index)
            0:return 'h08; 1:return 'h21; 2:return 'h42; 3:return 'h55; default:return 'h77;
        endcase
    endfunction
    function automatic byte unsigned pattern(input int index);
        case(index%8)
            0:return 'h00; 1:return 'hff; 2:return 'haa; 3:return 'h55;
            4:return 'ha5; 5:return 'h5a; 6:return 'h01; default:return 'h80;
        endcase
    endfunction
    function automatic int rate(input int i,input int normal,midrange);
        case(i%3) 0:return 4; 1:return normal; default:return midrange; endcase
    endfunction
    function automatic int burst_length(input int i);
        case(i) 0:return 1;1:return 2;2:return 4;3:return 8;4:return 9;5:return 16;default:return 32;endcase
    endfunction
    function automatic logic [31:0] next_random();
        rng^=rng<<13; rng^=rng>>17; rng^=rng<<5;
        return rng;
    endfunction

    task automatic bounds(input int route,output int remaining);
        // Full source residence in clocks, including guard sections, plus two-stage CDC,
        // handoff/scheduling/observation and conservative phase margin.
        int ingress_cycles,egress_cycles;
        case(source(route))
            0:ingress_cycles=10*bdiv;
            1:ingress_cycles=20*6;
            default:ingress_cycles=78*6;
        endcase
        case(sink(route))
            0:egress_cycles=10*bdiv;
            1:egress_cycles=18*sdiv;
            default:egress_cycles=80*idiv;
        endcase
        remaining=ingress_cycles+egress_cycles+32;
    endtask

    task automatic exhaust(input int count);
        for(int m=0;m<6;m++) begin
            setup(m);
            for(int j=0;j<count;j++) begin
                send(byte'(j));
                drain();
            end
            if(count==256) check(value_seen[m]==={256{1'b1}},"exhaustive 256-bit map");
        end
    endtask

    task automatic matrix;
        for(int m=0;m<6;m++) begin
            for(int row=0;row<8;row++) begin
                setup(m,rate(row,16,31),rate(row,8,13),rate(row,8,19),row%4,address_at(row%5));
                send(pattern(row),1,0,2+row%7,45+row*3);drain();
                $display("MATRIX,%0d,%0d,%0d,%0d,%0d,%02h,%02h",m,format,bdiv,sdiv,idiv,address,pattern(row));
            end
        end
    endtask

    task automatic bursts;
        int length,half_period;
        byte unsigned payload;
        for(int m=0;m<6;m++) begin
            setup(m,m==2?80:16);
            for(int row=0;row<7;row++) begin
                half_period=(m==1?90:m==4?360:75);
                length=burst_length(row);
                for(int j=0;j<length;j++) begin
                    case(row%5)
                        0:payload=byte'(j);
                        1:payload=byte'(255-j);
                        2:payload=(j%2)?8'haa:8'h55;
                        3:payload=8'ha5;
                        default:payload=byte'(next_random());
                    endcase
                    send(payload,1,0,row%2==0?1:31,half_period);
                end
                drain();
                $display("BURST,%0d,%0d,%0d,%0d",m,length,half_period,row%2==0?1:31);
            end
        end
    endtask

    task automatic fifo_stress;
        // Sink service is far longer than a full stimulus burst. One byte is
        // dispatched before the second arrives. The next eight fit the FIFO.
        for(int kind=0;kind<6;kind++) begin
            case(kind)
                0:setup(0,4,400);
                1:setup(1,5000,8);
                2:setup(3,8000,8);
                3:setup(2,4,8,400);
                4:setup(4,16,8,400);
                5:setup(5,16,400);
            endcase
            for(int round=0;round<2;round++) begin
                time start_time;
                start_time=$time;
                for(int j=0;j<12;j++) send(byte'(32*round+j),j<9);
                status_check('h0f27,source(mode)==2?'h0805:'h0825);
                write_cfg(0,mode,1);
                status_check('h0f07,'h0805);
                drain(1000000);
                $display("OVERLOAD,%0d,%0d,12,9,3,%0d",mode,round,$time-start_time);
                status_check('h27,source(mode)==2?'h02:'h22);
                write_cfg(6,1);
                send(8'ha5);drain(1000000);
            end
        end
        setup(0,4,400);
        for(int j=0;j<5;j++) send(byte'(j));
        #40;status_check('h0f03,'h0401);
        write_cfg(6,2);
        while(expected.size()>1) begin
            expected_t discard;
            discard=expected.pop_back();
            flushed++;
        end
        status_check('h0f03,'h0003);
        if (failures==0 && flushed==4) $display("FUNCTIONAL_BIN,fifo,flush");
        drain(1000000);
        // Same UART start phase, shifted by 724 clocks to coincide with the next FIFO pop.
        for(int full_case=0;full_case<2;full_case++) begin
            time launched;
            setup(0,4,40);write_cfg(6,1);
            @(negedge clk);#2;launched=$time;
            for(int j=0;j<(full_case?9:3);j++) send(byte'(j),1,0,0);
            #(7240-($time-launched));
            send(8'hc7,!full_case,0,0);
            drain(1000000);
            status_check('h20,full_case?'h20:0);
        end
`ifndef STAGE5_PIN_ONLY
        check(simultaneous_full>0 && simultaneous_partial>0,"simultaneous full and partial pin-scheduled boundaries");
        $display("FIFO_BOUNDARY,%0d,%0d",simultaneous_full,simultaneous_partial);
`endif
    endtask

    task automatic modes;
        bit a,d;
        for(int m=0;m<6;m++) begin
            for(int n=0;n<6;n++) if(m!=n) begin
                setup(m);send(byte'(m*16+n));drain();
                setup(n);send(byte'(128+n*16+m));drain();
                $display("TRANSITION,%0d,%0d,valid",m,n);
            end
            for(int invalid=6;invalid<=7;invalid++) begin
                setup(m);setup(invalid);status_check(8,8);
                attempted++;rejected++;uart_frame('h55);
                attempted++;rejected++;spi_frame('haa);
                attempted++;rejected++;i2c_frame('ha5,address,60,0,a,d);
                check(a,"invalid mode I2C address NACK");drain();
                $display("TRANSITION,%0d,%0d,invalid",m,invalid);
                setup(m);write_cfg(6,1);status_check(8,0);
                send('h5a);drain();$display("TRANSITION,%0d,%0d,invalid",invalid,m);
            end
        end
        setup(6);setup(7);$display("TRANSITION,6,7,invalid");
        setup(6);$display("TRANSITION,7,6,invalid");
        setup(0);write_cfg(0,0);write_cfg(6,1);
        send('hc3);drain();
    endtask

`ifndef STAGE5_PIN_ONLY
    task automatic lock_boundaries;
        for(int m=0;m<=3;m++) if(m!=2) begin
            setup(m,32,40,16);
            fork
                send('ha5,1,0,3,100);
                begin
                    case(source(m))
                        0:begin
                            wait(dut.u_urx.rx_active);
                            write_cfg(0,m,1);
                            wait(dut.u_urx.state==2'd2);write_cfg(1,16,1);
                            wait(dut.u_urx.state==2'd3);write_cfg(2,3,1);
                            $display("ARBITRATION,uart_start_data_stop");
                        end
                        1:begin
                            wait(dut.u_ss.rx_active);
                            write_cfg(2,3,1);
                            repeat(2) @(posedge spi_s_sclk);write_cfg(3,4,1);
                            repeat(6) @(posedge spi_s_sclk);write_cfg(0,5,1);
                            $display("ARBITRATION,spi_select_active_final_edge");
                        end
                        2:begin
                            wait(dut.u_is.rx_active);
                            write_cfg(4,'h77,1);
                            wait(dut.u_is.state==3'd1);write_cfg(5,4,1);
                            wait(dut.u_is.state==3'd3);write_cfg(0,0,1);
                            wait(dut.u_is.state==3'd4);write_cfg(2,3,1);
                            wait(dut.u_is.state==3'd6);write_cfg(1,8,1);
                            wait(dut.u_is.stop_det);write_cfg(0,0,1);
                            $display("ARBITRATION,i2c_start_address_ack_data_stop");
                        end
                    endcase
                end
            join
            drain();write_cfg(0,m);write_cfg(6,1);status_check('h10,0);
        end
        setup(0,16,100);
        fork
            send('hcc);
            begin
                wait(dut.src_valid);
                write_cfg(0,6,1);
                if (failures==0) $display("FUNCTIONAL_BIN,arbitration,reject");
                wait(dut.sink_start);
                // START is a single cycle. Observe the write decode from its falling edge.
                write_cfg(0,7,1);
                write_cfg(3,4,1);
                wait(dut.sink_done);
                write_cfg(0,6,1);
                // The previous commit consumed sink_done. The current falling
                // edge is the first safe host write slot after completion.
                cfg_addr=3;cfg_wdata=101;cfg_we=1;#1;
                check(!dut.cfg_rej && dut.xfer_done,"first safe idle write decode");
                @(negedge clk);cfg_we=0;#1;
                check(cfg_rdata==101,"first safe idle write committed");
                sdiv=101;
                $display("ARBITRATION,first_safe_idle_after_completion");
                if (failures==0) $display("FUNCTIONAL_BIN,arbitration,accept");
            end
        join
        drain(1000000);
        spi_s_cs_n=0;repeat(5) @(negedge clk);
        write_cfg(1,21);spi_s_cs_n=1;write_cfg(1,16);
        write_cfg(6,1);status_check('h10,0);
        // Characterization: the pin start occurs 3 ns before the write edge.
        // Only an unrelated register changes and the UART receive remains legal.
        @(negedge clk);cfg_addr=2;cfg_wdata=1;cfg_we=1;
        fork
            send(8'h33,1,0,2);
            begin
                #3;check(!dut.cfg_rej,"write precedes synchronized start");
                @(negedge clk);cfg_we=0;#1;
                check(cfg_rdata==1,"pre-observation write accepted");
                // Update the independent SPI decoder before the new transaction.
                format=1;
                $display("ARBITRATION,external_start_minus_3ns_accepted");
            end
        join
        drain();
    endtask

`endif
    task automatic errors;
        bit a,d;
        setup(0);
        attempted++;rejected++;
        uart_rxd=0;#9;uart_rxd=1;#210;
        status_check('h80,0);drain();
        attempted++;rejected++;
`ifdef STAGE5_PIN_ONLY
        uart_frame('h55,0);
`else
        fork
            uart_frame('h55,0);
            begin
                wait(dut.uart_rx_err);
                write_cfg(6,1);
            end
        join
`endif
        #200;status_check('h80,'h80);drain();
        if (failures==0) $display("FUNCTIONAL_BIN,errors,uart_framing");
        for(int i=1;i<=5;i+=2) for(int invalid=0;invalid<4;invalid++) write_cfg(i,invalid,1);
        write_cfg(7,0,1);status_check('h90,'h90);
        send('h5a);drain();status_check('h90,'h90);
        write_cfg(6,1);status_check('hf8,0);
        setup(2);
        for(int j=1;j<=2;j++) begin
            target_outcome=j;send('ha5,1,j);drain();status_check('h40,'h40);
            if (failures==0 && nacked==j) $display("FUNCTIONAL_BIN,errors,i2c_nack_%0d",j);
            target_outcome=0;send('h5a);drain();status_check('h40,'h40);
            write_cfg(6,1);status_check('h40,0);
        end
        setup(3);
        attempted++;rejected++;i2c_frame('haa,'h43,60,0,a,d);check(a,"address mismatch");
        attempted++;rejected++;i2c_frame('haa,address,60,1,a,d);check(a,"unsupported read direction");
        drain();send('h32);drain();
        setup(1);
        for(int j=1;j<=7;j++) begin
            attempted++;rejected++;
            #(j);spi_frame('haa,j,50+j);drain();
            if (failures==0) $display("FUNCTIONAL_BIN,errors,spi_partial_%0d",j);
        end
        send('hcc);drain();
        if (failures==0 && delivered==5) $display("FUNCTIONAL_BIN,errors,recovery");
    endtask

`ifndef STAGE5_PIN_ONLY
    task automatic resets;
        setup(0);
        uart_rxd=0;#70;attempted++;ingress_aborted++;reset_bridge();
        send('ha1);drain();
        setup(1);
        spi_s_cs_n=0;#70;attempted++;ingress_aborted++;reset_bridge();
        send('ha2);drain();
        setup(3);
        source_sda_low=1;#60;attempted++;ingress_aborted++;reset_bridge();
        send('ha3);drain();
        if (failures==0 && ingress_aborted==3) $display("FUNCTIONAL_BIN,reset,ingress");
        for(int phase=0;phase<2;phase++) begin
            setup(0);
            fork
                send(8'hd1);
                begin
                    if(phase==0) wait(dut.src_valid);
                    else wait(dut.sink_start);
                    reset_bridge(phase==0);
                end
            join
            drain();send(8'hd2);drain();
        end
        setup(0,4,400);
        for(int j=0;j<5;j++) send(byte'(j));
        #40;status_check('h0f07,'h0401);reset_bridge();drain();send(8'hd3);drain();
        if (failures==0 && aborted>=4) $display("FUNCTIONAL_BIN,reset,buffering");
        // Use a slow sink to hold a known one-plus-eight occupancy.
        setup(0,4,400);
        for(int j=0;j<9;j++) send(byte'(j));
        #40;status_check('h0f07,'h0805);reset_bridge();drain();send('ha4);drain();
        for(int m=0;m<3;m++) begin
            setup(m,32,80,40);
            send('ha5);wait(dut.sink_busy);reset_bridge();
            drain();send('ha6);drain();
            if (m==2 && failures==0 && aborted==18) $display("FUNCTIONAL_BIN,reset,egress");
        end
        write_cfg(0,6);status_check(8,8);reset_bridge();send('ha7);drain();
    endtask

`endif
    task automatic maximum;
        int bound;
        for(int m=0;m<6;m++) begin
            setup(m,(source(m)==0 || sink(m)==0)?65535:16,
                      sink(m)==1?65535:8,sink(m)==2?65535:8,m%4);
            bounds(m,bound);
            send(byte'(8'ha0+m));drain(bound);
            check(max_latency[m]<=bound*10,"bounded end-to-end latency");
            $display("MAXIMUM,%0d,%0d,%0d",m,bound,max_latency[m]);
        end
    endtask

    task automatic random_trials;
        int m,n,phase,period,setting;
        int unsigned code;
        n=0;
        while(n<200) begin
            code=next_random();
            m=int'(code%6);
            setting=int'((code>>8)%3);
            setup(m,rate(setting,16,27),rate(setting,8,15),rate(setting,8,17),
                  int'((code>>12)&3),address_at(int'((code>>16)%5)));
            for(int j=0;j<1+int'((code>>24)&3) && n<200;j++) begin
                phase=1+int'(next_random()%39);
                period=45+int'(next_random()%46);
                send(byte'(next_random()),1,0,phase,period);
                n++;
            end
            drain();
        end
    endtask

    task automatic performance;
        time begin_at;
        int begin_delivered;
        for(int m=0;m<6;m++) begin
            for(int row=0;row<3;row++) begin
                setup(m,rate(row,16,31),rate(row,8,13),rate(row,8,19));
                send(pattern(row));drain();
            end
            setup(m,m==2?80:16);
            begin_at=$time;begin_delivered=delivered;
            for(int i=0;i<32;i++) send(byte'(i),1,0,1,m==1?90:m==4?360:75);
            drain();
            $display("THROUGHPUT,%0d,%0d,%0d",m,delivered-begin_delivered,$time-begin_at);
        end
    endtask

    task automatic run_integrated_scenario;
        rng=seed!=0?seed:1;
        checks=0; failures=0; attempted=0; valid_ingress=0; accepted=0; dropped=0; rejected=0; flushed=0; aborted=0;
        egress=0; delivered=0; nacked=0; unexpected=0; missing=0; capacity_nack=0; ingress_aborted=0; handoff_aborted=0;
        occupancy=0; maximum_occupancy=0; simultaneous_full=0; simultaneous_partial=0;
        timing_rx_id=0; timing_pop_id=0; timing_start_id=0; timing_done_id=0;
        for(int m=0;m<6;m++) begin
            value_seen[m]=0;mode_count[m]=0;
            min_latency[m]=0;max_latency[m]=0;sum_latency[m]=0;
        end
        reset_bridge();
        case(scenario)
            "smoke":exhaust(2);
            "exhaustive":exhaust(256);
            "matrix":matrix();
            "burst":bursts();
            "fifo":fifo_stress();
            "modes":modes();
`ifdef STAGE5_PIN_ONLY
            "arbitration":pin_lock();
            "reset":pin_reset();
`else
            "arbitration":lock_boundaries();
            "reset":resets();
`ifdef STAGE6BR_RESET_CASES
            "resetextended":reset_extended();
`endif
`endif
            "errors":errors();
            "maximum":maximum();
            "random":random_trials();
            "performance":performance();
            default:check(0,"unknown scenario");
        endcase
        check(expected.size()==0,"resolved expectation queue");
        check(attempted==accepted+dropped+capacity_nack+rejected+ingress_aborted+handoff_aborted,"all ingress accounted");
        check(accepted==delivered+nacked+flushed+aborted,"all accepted bytes accounted");
        check(egress==delivered+nacked && unexpected==0 && missing==0,"all observed egress accounted");
        for(int m=0;m<6;m++)
            $display("MODE_RESULT,%0d,%0d,%0d,%0d,%0d,%0d,%064h",m,mode_count[m],$countones(value_seen[m]),
                min_latency[m],max_latency[m],sum_latency[m],value_seen[m]);
        $display("OCCUPANCY,%03h,%0d",occupancy,maximum_occupancy);
        $display("ACCOUNT,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d",
                 attempted,valid_ingress,accepted,dropped,rejected,egress,delivered,nacked,flushed,aborted,unexpected,missing,capacity_nack,ingress_aborted,handoff_aborted);
        $display("INTEGRATION_RESULT %s seed=%0d checks=%0d failures=%0d delivered=%0d",scenario,seed,checks,failures,delivered);
    endtask

`ifdef STAGE4C_UNIFIED
    task automatic unified_case(input string name,input int unsigned run_seed);
        scenario=name;
        seed=run_seed;
        $display("UNIFIED_BEGIN,%s,%0d",scenario,seed);
        fork : bounded_case
            begin
                run_integrated_scenario();
                if(failures!=0) $fatal(1,"unified scenario failed: %s",scenario);
            end
            begin
                #400000000;
                $fatal(1,"unified scenario watchdog: %s",scenario);
            end
        join_any
        disable bounded_case;
    endtask

    initial begin
        unified_case("smoke",1);
        unified_case("exhaustive",1);
        unified_case("matrix",1);
        unified_case("burst",1);
        unified_case("fifo",1);
        unified_case("modes",1);
        unified_case("arbitration",1);
        unified_case("errors",1);
        unified_case("reset",1);
        unified_case("maximum",1);
        unified_case("random",1);
        unified_case("random",7);
        unified_case("random",42);
        unified_case("random",123);
        unified_case("random",2026);
        unified_case("performance",1);
        $display("UNIFIED_PASS");
        $finish;
    end
`else
    initial begin
        if($value$plusargs("CASE=%s",scenario)) begin end
        if($value$plusargs("SEED=%d",seed)) begin end
        if($test$plusargs("WAVES")) begin
            $dumpfile("bridge.vcd");$dumpvars(0,tb_bridge_integrated);
        end
`ifdef STAGE5_PIN_ONLY
        // The default UNISIM startup GSR pulse has completed before the first case.
        #200;
`endif
        run_integrated_scenario();
        $finish;
    end
`endif
