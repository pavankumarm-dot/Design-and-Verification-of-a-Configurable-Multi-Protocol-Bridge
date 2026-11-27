
//=====================================================================
// i2c_slave.v : write-only I2C target (7-bit address match)
// rx_ready = 0 makes the slave NACK the data byte (models a full FIFO)
// rx_valid : 1-cycle pulse when a data byte was ACKed (rx_data valid)
// addr_hit : 1-cycle pulse when own address + W was ACKed
// nack_sent: 1-cycle pulse when a data byte was NACKed (rx_ready = 0)
//=====================================================================
module i2c_slave (
    input  wire       clk,
    input  wire       rst_n,
    input  wire [6:0] own_addr,
    input  wire       rx_ready,
    input  wire       scl_i,
    input  wire       sda_i,
    output reg        sda_o,        // 1 = release, 0 = pull low
    output reg  [7:0] rx_data,
    output reg        rx_valid,
    output reg        addr_hit,
    output reg        nack_sent,
    output wire       rx_active,
    output wire       busy
);
    localparam [2:0] S_IDLE     = 3'd0,
                     S_ADDR     = 3'd1,
                     S_ADDR_CHK = 3'd2,
                     S_ADDR_ACK = 3'd3,
                     S_DATA     = 3'd4,
                     S_DATA_CHK = 3'd5,
                     S_DATA_ACK = 3'd6,
                     S_IGN      = 3'd7;   // not addressed / NACKed: wait for STOP/START

    (* ASYNC_REG = "TRUE" *) reg scl_m, scl_s;
    reg scl_p;
    (* ASYNC_REG = "TRUE" *) reg sda_m, sda_s;
    reg sda_p;
    reg [2:0] state;
    reg [3:0] bit_cnt;
    reg [7:0] sh;

    wire scl_rise  =  scl_s & ~scl_p;
    wire scl_fall  = ~scl_s &  scl_p;
    wire start_det =  scl_s &  sda_p & ~sda_s;   // SDA falls while SCL high
    wire stop_det  =  scl_s & ~sda_p &  sda_s;   // SDA rises while SCL high
    assign busy = (state != S_IDLE);
    assign rx_active = busy || start_det;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            scl_m <= 1'b1; scl_s <= 1'b1; scl_p <= 1'b1;
            sda_m <= 1'b1; sda_s <= 1'b1; sda_p <= 1'b1;
            state <= S_IDLE; bit_cnt <= 4'd0; sh <= 8'd0;
            sda_o <= 1'b1; rx_data <= 8'd0;
            rx_valid <= 1'b0; addr_hit <= 1'b0; nack_sent <= 1'b0;
        end else begin
            scl_m <= scl_i; scl_s <= scl_m; scl_p <= scl_s;
            sda_m <= sda_i; sda_s <= sda_m; sda_p <= sda_s;
            rx_valid <= 1'b0; addr_hit <= 1'b0; nack_sent <= 1'b0;

            if (start_det) begin
                state <= S_ADDR; bit_cnt <= 4'd0; sda_o <= 1'b1;
            end else if (stop_det) begin
                state <= S_IDLE; bit_cnt <= 4'd0; sda_o <= 1'b1;
            end else begin
                case (state)
                    S_ADDR: if (scl_rise) begin
                        sh <= {sh[6:0], sda_s};
                        if (bit_cnt == 4'd7) state <= S_ADDR_CHK;
                        else bit_cnt <= bit_cnt + 4'd1;
                    end

                    S_ADDR_CHK: if (scl_fall) begin
                        if (sh[7:1] == own_addr && sh[0] == 1'b0) begin
                            sda_o <= 1'b0; addr_hit <= 1'b1; state <= S_ADDR_ACK;
                        end else state <= S_IGN;
                    end

                    S_ADDR_ACK: if (scl_fall) begin
                        sda_o <= 1'b1; bit_cnt <= 4'd0; state <= S_DATA;
                    end

                    S_DATA: if (scl_rise) begin
                        sh <= {sh[6:0], sda_s};
                        if (bit_cnt == 4'd7) state <= S_DATA_CHK;
                        else bit_cnt <= bit_cnt + 4'd1;
                    end

                    S_DATA_CHK: if (scl_fall) begin
                        if (rx_ready) begin
                            sda_o <= 1'b0; rx_data <= sh; rx_valid <= 1'b1;
                            state <= S_DATA_ACK;
                        end else begin
                            nack_sent <= 1'b1; state <= S_IGN;   // SDA stays released = NACK
                        end
                    end

                    S_DATA_ACK: if (scl_fall) begin
                        sda_o <= 1'b1; bit_cnt <= 4'd0; state <= S_DATA;
                    end

                    default: ;   // S_IDLE, S_IGN: wait for START/STOP
                endcase
            end
        end
    end
endmodule
