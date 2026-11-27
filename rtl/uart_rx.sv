
//=====================================================================
// uart_rx.v : 8N1 UART receiver (synthesizable)
// 2-FF input synchronizer, start-bit validation at mid-bit,
// samples each data bit at its center.
//=====================================================================
module uart_rx (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [15:0] baud_div,   // must be >= 4
    input  wire        rx,
    output reg  [7:0]  rx_data,
    output reg         rx_valid,   // 1-cycle pulse, rx_data valid
    output wire        rx_active,
    output reg         frame_err   // 1-cycle pulse, stop bit was not 1
);
    localparam [1:0] S_IDLE  = 2'd0,
                     S_START = 2'd1,
                     S_DATA  = 2'd2,
                     S_STOP  = 2'd3;

    (* ASYNC_REG = "TRUE" *) reg rx_m, rx_s;          // synchronizer
    reg [1:0]  state;
    reg [15:0] cnt;
    reg [2:0]  bit_idx;
    reg [7:0]  shreg;

    assign rx_active = (state != S_IDLE) || !rx_s;

    wire [15:0] last   = baud_div - 16'd1;
    wire [15:0] half_m1 = (baud_div >> 1) - 16'd1;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_m <= 1'b1; rx_s <= 1'b1;
        end else begin
            rx_m <= rx; rx_s <= rx_m;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state     <= S_IDLE;
            cnt       <= 16'd0;
            bit_idx   <= 3'd0;
            shreg     <= 8'd0;
            rx_data   <= 8'd0;
            rx_valid  <= 1'b0;
            frame_err <= 1'b0;
        end else begin
            rx_valid  <= 1'b0;
            frame_err <= 1'b0;
            case (state)
                S_IDLE: begin
                    cnt <= 16'd0;
                    if (rx_s == 1'b0) state <= S_START;   // falling edge seen
                end

                S_START: begin                            // check mid start bit
                    if (cnt == half_m1) begin
                        cnt <= 16'd0;
                        if (rx_s == 1'b0) begin
                            bit_idx <= 3'd0;
                            state   <= S_DATA;
                        end else state <= S_IDLE;         // glitch, reject
                    end else cnt <= cnt + 16'd1;
                end

                S_DATA: begin                             // sample at bit centers
                    if (cnt == last) begin
                        cnt   <= 16'd0;
                        shreg <= {rx_s, shreg[7:1]};      // LSB first
                        if (bit_idx == 3'd7) state <= S_STOP;
                        else bit_idx <= bit_idx + 3'd1;
                    end else cnt <= cnt + 16'd1;
                end

                S_STOP: begin                             // mid stop bit
                    if (cnt == last) begin
                        cnt   <= 16'd0;
                        state <= S_IDLE;
                        if (rx_s == 1'b1) begin
                            rx_data  <= shreg;
                            rx_valid <= 1'b1;
                        end else frame_err <= 1'b1;
                    end else cnt <= cnt + 16'd1;
                end
            endcase
        end
    end
endmodule
