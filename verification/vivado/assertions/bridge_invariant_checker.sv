module bridge_invariant_checker(
    input logic clk,rst_n,
    input logic [2:0] route,
    input logic [2:0] starts,
    input logic start, done, source_valid, busy, sink_busy, sink_done,
    input logic [1:0] state,
    input logic full, empty, pop, flush, overflow, underflow,
    input logic [3:0] count, write_pointer, read_pointer,
    input logic cfg_we,cfg_rej,cfg_lock,clear_flags,
    input logic [2:0] cfg_addr,
    input logic [15:0] cfg_wdata, cfg_rdata, status, baud_div, spi_div, i2c_div,
    input logic [1:0] spi_cfg,
    input logic [6:0] i2c_addr,
    input logic [2:0] ingress_active,
    input logic mode_error,rejected_activity,uart_error,source_error,sink_nack,
    input logic uart_txd,uart_valid,uart_busy,
    input logic spi_cs,spi_sclk,cpol,spi_abort,spi_valid,
    input logic scl_release,sda_release,sda_in,i2c_src_en,i2c_slave_release,
    input logic i2c_nack_addr,i2c_nack_data,i2c_valid,i2c_no_capacity,
    input logic [2:0] i2c_state
);
    localparam int RULES=25;
    string names[RULES]='{
        "R_RESET","R_ROUTE","R_FIFO_RANGE","R_FIFO_FLAGS","R_FIFO_EMPTY_POP",
        "R_FIFO_EVENTS","R_FIFO_UPDATE","R_FIFO_POINTERS","R_LOCK","R_CONFIG_STABLE",
        "R_CONFIG_DECODE","R_CTRL","R_STATUS","R_STATE","R_STICKY","R_UART_IDLE",
        "R_UART_START","R_UART_RX","R_SPI_ALIGN","R_SPI_EDGES","R_SPI_RX",
        "R_I2C_SIGNAL","R_I2C_GATE","R_I2C_NACK","R_KNOWN"
    };
    longint unsigned enabled=0, hits[RULES], failures[RULES];
    bit history=0, reset_seen=0;
    logic [3:0] next_count,next_write,next_read;
    logic [60:0] held_config;
    logic [4:0] expected_errors;
    logic [1:0] next_state;
    logic reject_previous,uart_started,cs_previous=1,sclk_previous=0,sda_previous=1;
    logic done_previous;
    int spi_edges=0;
    wire [60:0] configuration={route,baud_div,spi_div,i2c_div,spi_cfg,i2c_addr,1'b0};
    wire issue_lock=(route<6 && (((route==0 || route==2) && ingress_active[0]) ||
                    ((route==1 || route==4) && ingress_active[1]) ||
                    ((route==3 || route==5) && ingress_active[2]))) ||
                    source_valid || !empty || busy || (route<6 && sink_busy);
    wire divider_write=(cfg_addr==1 || cfg_addr==3 || cfg_addr==5);
    wire reject_expected=cfg_we && ((cfg_addr<6 && issue_lock) || cfg_addr==7 ||
                                     (divider_write && cfg_wdata<4));
    wire write_ok=source_valid&&!full&&!flush;
    wire read_ok=pop&&!empty&&!flush;

    function automatic logic [2:0] destination(input logic [2:0] m);
        case(m) 0,5:return 2;1,3:return 1;2,4:return 4;default:return 0;endcase
    endfunction
    task automatic rule(input int index,input logic activate,ok);
        if(activate) begin
            hits[index]++;
            if(ok!==1'b1) begin
                failures[index]++;
                if(failures[index]<=4) $display("ASSERT_FAIL %s time=%0t",names[index],$time);
            end
        end
    endtask

    initial for(int j=0;j<RULES;j++) begin hits[j]=0;failures[j]=0;end

    always @(posedge clk or negedge rst_n) begin
        if(!rst_n) begin
            rule(0,reset_seen,
                uart_txd && spi_cs && !spi_sclk && scl_release && sda_release && empty &&
                count==0 && !busy && status[7:3]==0 && state==0 && route==0 &&
                baud_div==16 && spi_div==8 && i2c_div==8 && i2c_addr==7'h42 && spi_cfg==0);
            reset_seen=1;history=0;cs_previous=1;sclk_previous=0;sda_previous=1;spi_edges=0;
        end else begin
            enabled++;
            rule(1,start || starts!=0 || route>=6,starts===(start?destination(route):3'b0) &&
                  (route<6 || (!source_valid && !start)) && (!start || !sink_busy));
            rule(2,1,count<=8);
            rule(3,1,full===(count==8) && empty===(count==0));
            rule(4,pop || underflow,!empty && !underflow);
            rule(5,source_valid || pop || flush,overflow===(source_valid&&full&&!flush) &&
                  underflow===(pop&&empty&&!flush));
            rule(6,history,count===next_count);
            rule(7,history,write_pointer===next_write && read_pointer===next_read);
            rule(8,cfg_we || issue_lock,cfg_lock===issue_lock);
            rule(9,history && reject_previous,configuration===held_config);
            rule(10,cfg_we,cfg_rej===reject_expected && baud_div>=4 && spi_div>=4 && i2c_div>=4);
            rule(11,cfg_we || clear_flags || flush,flush===(cfg_we && !reject_expected &&
                  (cfg_addr==0 || (cfg_addr==6 && cfg_wdata[1]))) &&
                  clear_flags===(cfg_we && cfg_addr==6 && cfg_wdata[0]));
            rule(12,cfg_addr==7,cfg_rdata===status);
            rule(13,1,state<=2 && (!history || (state===next_state && done===done_previous)));
            rule(14,history,status[7:3]===expected_errors);
            rule(15,!uart_busy,uart_txd);
            rule(16,history && uart_started,!uart_txd);
            rule(17,uart_error || uart_valid,!(uart_error && uart_valid));
            rule(18,cs_previous!==spi_cs,spi_sclk===cpol);
            if(!spi_cs && !cs_previous && spi_sclk!==sclk_previous) spi_edges++;
            rule(19,!cs_previous && spi_cs,spi_edges==16);
            if(spi_cs) spi_edges=0;
            rule(20,spi_abort,!spi_valid);
            rule(21,scl_release && sda_in!==sda_previous,i2c_state==1 || i2c_state==6);
            rule(22,!i2c_src_en,i2c_slave_release);
            rule(23,(i2c_nack_addr && !start) || i2c_nack_data || i2c_no_capacity,(!i2c_nack_addr || start ||
                  (i2c_state!=3'd4 && i2c_state!=3'd5)) && (!i2c_no_capacity || !i2c_valid));
            rule(24,1,!$isunknown({configuration,state,count,starts,start,done,sink_done,cfg_rej}));

            next_count=flush?0:(count+4'(write_ok)-4'(read_ok));
            next_write=flush?0:(write_pointer+4'(write_ok));
            next_read=flush?0:(read_pointer+4'(read_ok));
            held_config=configuration;
            reject_previous=reject_expected;
            expected_errors=(clear_flags?5'b0:status[7:3]) |
                            {source_error,(state==2 && sink_done && sink_nack),overflow,cfg_rej,(mode_error||rejected_activity)};
            case(state)
                0:next_state=pop?1:0;
                1:next_state=2;
                2:next_state=sink_done?0:2;
                default:next_state=0;
            endcase
            done_previous=(state==2 && sink_done);
            uart_started=starts[0];
            cs_previous=spi_cs;sclk_previous=spi_sclk;sda_previous=sda_in;
            history=1;reset_seen=0;
        end
    end

    final begin
        for(int j=0;j<RULES;j++)
            $display("RULE_REPORT,%s,%0d,%0d,%0d",names[j],enabled,hits[j],failures[j]);
    end
endmodule

