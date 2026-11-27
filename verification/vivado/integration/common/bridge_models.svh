    task automatic check(input logic condition,input string why);
        checks++;
        if(condition !== 1'b1) begin
            failures++;
            if(failures<=30) $display("INTEGRATION_FAIL case=%s mode=%0d id=%0d t=%0t %s",scenario,mode,attempted,$time,why);
        end
    endtask

    function automatic int source(input int m);
        case(m) 0,2:return 0; 1,4:return 1; default:return 2; endcase
    endfunction
    function automatic int sink(input int m);
        case(m) 1,3:return 0; 0,5:return 1; default:return 2; endcase
    endfunction

    task automatic write_cfg(input int a,input int v,input bit reject=0);
        logic [15:0] before_value;
        @(negedge clk); cfg_addr=3'(a); #1; before_value=cfg_rdata;
        cfg_wdata=16'(v);cfg_we=1; #1;
`ifndef STAGE5_PIN_ONLY
        check(dut.cfg_rej===reject,$sformatf("register %0d reject=%0b",a,reject));
`endif
        @(negedge clk);cfg_we=0;#1;
        if(a<6) check(cfg_rdata===(reject?before_value:16'(v)),"configuration readback");
        if(reject) begin
            cfg_addr=7;#1; check(cfg_rdata[4],"sticky configuration rejection");
        end
    endtask

    task automatic setup(input int m,input int baud=16,spi=8,i2c=8,fmt=0,addr='h42);
        write_cfg(1,baud);
        write_cfg(2,fmt);
        write_cfg(3,spi);
        write_cfg(4,addr);
        write_cfg(5,i2c);
        write_cfg(0,m);
        mode=m; bdiv=baud; sdiv=spi; idiv=i2c; format=fmt; address=addr;
        spi_s_sclk=format[0];
        repeat(5) @(negedge clk);
    endtask

    task automatic uart_frame(input byte unsigned data,input bit stop=1);
        uart_rxd=0; #(10*bdiv);
        for(int j=0;j<8;j++) begin uart_rxd=data[j]; #(10*bdiv); end
        uart_rxd=stop;
        if(stop) #(10*bdiv);
        else #(9*bdiv);
        uart_rxd=1;
    endtask

    task automatic spi_frame(input byte unsigned data,input int bits=8,half_ns=60);
        spi_s_sclk=format[0]; spi_s_cs_n=0;
        #(half_ns*2);
        for(int j=7;j>=8-bits;j--) begin
            if(!format[1]) spi_s_mosi=data[j];
            #(half_ns);spi_s_sclk=!format[0];
            if(format[1]) spi_s_mosi=data[j];
            else check(spi_s_miso===1'b0,"fixed SPI reply");
            #(half_ns);spi_s_sclk=format[0];
            if(format[1]) check(spi_s_miso===1'b0,"fixed SPI reply");
        end
        #(half_ns);spi_s_cs_n=1;#(half_ns);
    endtask

    task automatic i2c_byte(input byte unsigned data,input int q, output bit nack);
        for(int j=7;j>=0;j--) begin
            source_sda_low=!data[j]; #(q);source_scl_low=0;
            #(2*q);source_scl_low=1; #(q);
        end
        source_sda_low=0; #(q);source_scl_low=0;
        #(q);nack=(ssda!==1'b0);
        #(q);source_scl_low=1;#(q);
    endtask

    task automatic i2c_frame(input byte unsigned data,input int addr,q,input bit read_dir,output bit addr_nack,data_nack);
        source_sda_low=1; #(q);source_scl_low=1; #(q);
        i2c_byte({7'(addr),read_dir},q,addr_nack);
        data_nack=0;
        if(!addr_nack) i2c_byte(data,q,data_nack);
        source_sda_low=1; #(q);source_scl_low=0; #(q);
        source_sda_low=0; #(2*q);
    endtask

    task automatic send(input byte unsigned data,input bit accept_byte=1,input int outcome=0,
                        input int phase=2,period=60);
        bit a,d;
        expected_t e;
        time pin_start;
        #(phase);pin_start=$time;
        attempted++;
        valid_ingress++;
        if(scenario=="random")
            $display("RANDOM_STIMULUS,%0d,%0d,%0d,%02h,%0d,%0d,%0d,%0d,%02h,%0d,%0d,%0d",
                     seed,attempted,mode,data,bdiv,sdiv,idiv,format,address,phase,period,$time);
        if(accept_byte) begin
            accepted++;
            e.id=attempted; e.route=mode; e.payload=data; e.outcome=outcome;
            e.address=address; e.launched=$time; e.baud=bdiv; e.spi=sdiv; e.i2c=idiv;
            if($test$plusargs("INJECT") && attempted==1) e.payload=data^8'h01;
            expected.push_back(e);
        end else if(source(mode)==2) capacity_nack++; else dropped++;
        case(source(mode))
            0: uart_frame(data);
            1: spi_frame(data,8,period);
            2: begin
                i2c_frame(data,address,period,0,a,d);
                check(!a && d===!accept_byte,"I2C ingress ACK contract");
            end
        endcase
        if(scenario=="performance" || scenario=="maximum")
            $display("SOURCE_TIMING,%0d,%0d,%0d",attempted,pin_start,$time);
    endtask

    task automatic drain(input int limit=100000);
        bit idle;
        cfg_addr=7;
        idle=0;
        // Public status confirms downstream completion after the monitor consumes a frame.
        for(int cycles=0;cycles<limit && !idle;cycles++) begin
            #10;
            idle=(expected.size()==0 && cfg_rdata[1:0]===2'b10);
        end
        if(!idle) begin
            missing+=expected.size();
            check(0,$sformatf("configuration-derived deadline, pending=%0d status=%04h",expected.size(),cfg_rdata));
            $finish;
        end
        #40;
        check(cfg_rdata[11:8]===0 && cfg_rdata[1:0]===2'b10,"drained STATUS");
    endtask

    task automatic observe(input int protocol_id,input byte unsigned payload,input int outcome,
                           input int addr,input time began,ended,input bit frame_ok);
        expected_t e;
        time elapsed, duration;
        bit data_matches, route_matches;
        egress++;
        if(expected.size()==0) begin
            unexpected++;
            check(0,"unexpected egress or duplicate");
            return;
        end
        e=expected.pop_front();
        route_matches=(sink(e.route)==protocol_id);
        data_matches=(outcome==1 || payload===e.payload);
        check(route_matches,"destination protocol");
        check(frame_ok,"protocol framing and timing");
        check(outcome==e.outcome,"ACK/NACK outcome");
        check(data_matches,$sformatf("payload expected=%02h observed=%02h",e.payload,payload));
        if(protocol_id==2) check(addr==e.address,"I2C target address");
        elapsed=ended-e.launched;
        duration=ended-began;
        if(frame_ok && route_matches && data_matches && outcome==e.outcome && (protocol_id!=2 || addr==e.address)) begin
            if(outcome==0) begin
                delivered++;
                value_seen[e.route][e.payload]=1;
                mode_count[e.route]++;
                sum_latency[e.route]+=elapsed;
                if(mode_count[e.route]==1 || elapsed<min_latency[e.route]) min_latency[e.route]=elapsed;
                if(elapsed>max_latency[e.route]) max_latency[e.route]=elapsed;
            end else nacked++;
        end
`ifndef STAGE5_PIN_ONLY
        if(scenario=="random" || scenario=="maximum" || scenario=="performance" || $test$plusargs("WAVES"))
`endif
            $display("TRANSACTION,%s,%0d,%0d,%0d,%02h,%02h,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d",
                     scenario,seed,e.id,e.route,e.payload,payload,e.outcome,outcome,
                     elapsed,duration,ended,e.baud,e.spi,e.i2c,e.address);
    endtask
