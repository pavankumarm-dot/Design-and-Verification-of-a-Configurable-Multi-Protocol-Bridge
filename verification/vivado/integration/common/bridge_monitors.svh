    bit uart_measuring,uart_edge_ok;
    time uart_began;
    int uart_width;
    always @(uart_txd) if(rst_n && uart_measuring && $time>uart_began)
        uart_edge_ok&=(($time-uart_began)%uart_width==0);

    initial forever begin : monitor_uart
        logic [7:0] received;
        bit ok;
        int width;
        time start_at;
        @(negedge uart_txd);
        if(rst_n) begin
            width=10*bdiv;
            start_at=$time;uart_began=start_at;uart_width=width;uart_edge_ok=1;uart_measuring=1;
            fork : uart_observation
                begin
                    #(width/2);ok=(uart_txd===0);
                    for(int j=0;j<8;j++) begin #(width);received[j]=uart_txd;end
                    #(width);ok&=(uart_txd===1);
                    #(width/2-1);
                    observe(0,received,0,0,start_at,start_at+10*width,ok && uart_edge_ok);
                end
                begin @(negedge rst_n); end
            join_any
            disable uart_observation;uart_measuring=0;
        end
    end

    time spi_last_edge, spi_began;
    logic [7:0] spi_decoded;
    int spi_edges;
    bit spi_ok;
    always @(negedge spi_m_cs_n) if(rst_n) begin
        spi_began=$time;spi_last_edge=$time;spi_edges=0;spi_decoded=0;
        spi_ok=(spi_m_sclk===format[0]);
    end
    always @(spi_m_sclk) if(rst_n && !spi_m_cs_n) begin
        spi_ok&=(spi_m_sclk===(spi_edges[0]?format[0]:!format[0]));
        spi_ok&=($time-spi_last_edge==(spi_edges==0?20:10)*sdiv);
        if(spi_edges[0]===format[1]) spi_decoded={spi_decoded[6:0],spi_m_mosi};
        spi_edges++;
        spi_last_edge=$time;
    end
    always @(posedge spi_m_cs_n) if(rst_n) begin
        observe(1,spi_decoded,0,0,spi_began,$time,
                spi_ok && spi_edges==16 && spi_m_sclk===format[0] && $time-spi_last_edge==10*sdiv);
    end

    task automatic target_byte(input bit nack,output logic [7:0] decoded,output bit ok);
        time prior;
        ok=1;
        for(int j=7;j>=0;j--) begin
            @(posedge mscl);
            if(j!=7) ok&=($time-prior==40*idiv);
            prior=$time;
            #1;decoded[j]=msda;
            @(negedge mscl);#1;
        end
        target_sda_low=!nack;
        @(posedge mscl);#1;
        ok&=(msda===nack && i2c_m_sda_o===1'b1);
        @(negedge mscl);#1;target_sda_low=0;
    endtask

    initial forever begin : monitor_i2c
        logic [7:0] address_byte,data_byte;
        bit address_ok,data_ok,stop_ok;
        int outcome;
        time started;
        @(negedge msda);
        if(rst_n && mscl===1'b1) begin
            started=$time;outcome=target_outcome;
            fork : i2c_observation
                begin
                    target_byte(outcome==1,address_byte,address_ok);
                    data_ok=1;data_byte=0;
                    if(outcome!=1) target_byte(outcome==2,data_byte,data_ok);
                    @(posedge mscl);#1;stop_ok=(msda===0);
                    fork : stop_observation
                        begin @(posedge msda);stop_ok&=(mscl===1'b1);end
                        begin @(negedge mscl);stop_ok=0;end
                    join_any
                    disable stop_observation;
                    observe(2,data_byte,outcome,int'(address_byte[7:1]),started,$time,
                        address_ok && !address_byte[0] && data_ok && stop_ok &&
                        $time-started==(outcome==1?41:77)*idiv*10);
                end
                begin @(negedge rst_n); end
            join_any
            disable i2c_observation;
            target_sda_low=0;
        end
    end
