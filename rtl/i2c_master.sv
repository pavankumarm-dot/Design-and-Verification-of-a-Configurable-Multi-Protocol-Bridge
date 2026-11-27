
//=====================================================================
// i2c_master.v : write-only I2C master (7-bit address, 1 data byte)
// START | addr+W | ACK | data | ACK | STOP
// clk_div = clk cycles per QUARTER SCL period (>=4)
// scl_o/sda_o : 1 = release line, 0 = pull low (open-drain)
//=====================================================================
module i2c_master (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [15:0] clk_div,
    input  wire        start,       // 1-cycle pulse, ignored while busy
    input  wire [6:0]  addr,
    input  wire [7:0]  wdata,
    output reg         scl_o,
    output reg         sda_o,
    input  wire        sda_i,       // bus value (for ACK sampling)
    output wire        busy,
    output reg         done,        // 1-cycle pulse after STOP
    output reg         nack_addr,   // valid at/after done, cleared on start
    output reg         nack_data
);
    localparam [2:0] S_IDLE  = 3'd0,
                     S_START = 3'd1,
                     S_ADDR  = 3'd2,
                     S_AACK  = 3'd3,
                     S_DATA  = 3'd4,
                     S_DACK  = 3'd5,
                     S_STOP  = 3'd6;

    reg [2:0]  state;
    reg [1:0]  q;                   // quarter-period step 0..3
    reg [15:0] cnt;
    reg [2:0]  bit_idx;
    reg [7:0]  sh, data_l;
    (* ASYNC_REG = "TRUE" *) reg sda_m, sda_s;        // input synchronizer

    wire [15:0] last = clk_div - 16'd1;
    wire        tick = (cnt == last);
    assign busy = (state != S_IDLE);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin sda_m <= 1'b1; sda_s <= 1'b1; end
        else        begin sda_m <= sda_i; sda_s <= sda_m; end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_IDLE; q <= 2'd0; cnt <= 16'd0; bit_idx <= 3'd0;
            sh <= 8'd0; data_l <= 8'd0;
            scl_o <= 1'b1; sda_o <= 1'b1;
            done <= 1'b0; nack_addr <= 1'b0; nack_data <= 1'b0;
        end else begin
            done <= 1'b0;
            if (state == S_IDLE) begin
                scl_o <= 1'b1; sda_o <= 1'b1;
                cnt <= 16'd0;  q <= 2'd0;
                if (start) begin
                    sh        <= {addr, 1'b0};      // R/W = 0 (write)
                    data_l    <= wdata;
                    nack_addr <= 1'b0;
                    nack_data <= 1'b0;
                    state     <= S_START;
                end
            end else if (!tick) begin
                cnt <= cnt + 16'd1;
            end else begin
                cnt <= 16'd0;
                q   <= q + 2'd1;
                case (state)
                    S_START: begin
                        if (q == 2'd0) begin sda_o <= 1'b1; scl_o <= 1'b1; end
                        if (q == 2'd1) sda_o <= 1'b0;                 // START
                        if (q == 2'd3) begin
                            scl_o <= 1'b0; bit_idx <= 3'd7; state <= S_ADDR;
                        end
                    end
                    S_ADDR: begin
                        if (q == 2'd0) sda_o <= sh[7];
                        if (q == 2'd1) scl_o <= 1'b1;
                        if (q == 2'd3) begin
                            scl_o <= 1'b0;
                            sh    <= {sh[6:0], 1'b0};
                            if (bit_idx == 3'd0) state <= S_AACK;
                            else bit_idx <= bit_idx - 3'd1;
                        end
                    end
                    S_AACK: begin
                        if (q == 2'd0) sda_o <= 1'b1;                 // release for ACK
                        if (q == 2'd1) scl_o <= 1'b1;
                        if (q == 2'd2) nack_addr <= sda_s;            // 0 = ACK
                        if (q == 2'd3) begin
                            scl_o <= 1'b0;
                            if (nack_addr) state <= S_STOP;
                            else begin sh <= data_l; bit_idx <= 3'd7; state <= S_DATA; end
                        end
                    end
                    S_DATA: begin
                        if (q == 2'd0) sda_o <= sh[7];
                        if (q == 2'd1) scl_o <= 1'b1;
                        if (q == 2'd3) begin
                            scl_o <= 1'b0;
                            sh    <= {sh[6:0], 1'b0};
                            if (bit_idx == 3'd0) state <= S_DACK;
                            else bit_idx <= bit_idx - 3'd1;
                        end
                    end
                    S_DACK: begin
                        if (q == 2'd0) sda_o <= 1'b1;
                        if (q == 2'd1) scl_o <= 1'b1;
                        if (q == 2'd2) nack_data <= sda_s;
                        if (q == 2'd3) begin scl_o <= 1'b0; state <= S_STOP; end
                    end
                    S_STOP: begin
                        if (q == 2'd0) sda_o <= 1'b0;                 // SCL is low here
                        if (q == 2'd1) scl_o <= 1'b1;
                        if (q == 2'd2) sda_o <= 1'b1;                 // STOP: SDA rises while SCL high
                        if (q == 2'd3) begin done <= 1'b1; state <= S_IDLE; end
                    end
                    default: state <= S_IDLE;
                endcase
            end
        end
    end
endmodule
