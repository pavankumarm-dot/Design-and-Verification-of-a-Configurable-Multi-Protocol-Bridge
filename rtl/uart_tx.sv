//=====================================================================
// uart_tx.v : 8N1 UART transmitter (synthesizable)
// baud_div = clock cycles per bit (>=2)
//=====================================================================
module uart_tx (
    input  wire        clk,
    input  wire        rst_n,      // async active-low reset
    input  wire [15:0] baud_div,
    input  wire        tx_start,   // 1-cycle pulse, ignored while busy
    input  wire [7:0]  tx_data,
    output reg         tx,         // serial line, idles high
    output wire        busy,
    output reg         tx_done     // 1-cycle pulse after stop bit
);
    localparam [1:0] S_IDLE  = 2'd0,
                     S_START = 2'd1,
                     S_DATA  = 2'd2,
                     S_STOP  = 2'd3;

    reg [1:0]  state;
    reg [15:0] cnt;
    reg [2:0]  bit_idx;
    reg [7:0]  shreg;

    wire [15:0] last = baud_div - 16'd1;   // last count of each bit period
    assign busy = (state != S_IDLE);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state   <= S_IDLE;
            cnt     <= 16'd0;
            bit_idx <= 3'd0;
            shreg   <= 8'd0;
            tx      <= 1'b1;
            tx_done <= 1'b0;
        end else begin
            tx_done <= 1'b0;
            case (state)
                S_IDLE: begin
                    tx <= 1'b1;
                    if (tx_start) begin
                        shreg <= tx_data;
                        cnt   <= 16'd0;
                        tx    <= 1'b0;          // start bit
                        state <= S_START;
                    end
                end

                S_START: begin
                    if (cnt == last) begin
                        cnt     <= 16'd0;
                        tx      <= shreg[0];    // first data bit (LSB)
                        shreg   <= {1'b0, shreg[7:1]};
                        bit_idx <= 3'd0;
                        state   <= S_DATA;
                    end else cnt <= cnt + 16'd1;
                end

                S_DATA: begin
                    if (cnt == last) begin
                        cnt <= 16'd0;
                        if (bit_idx == 3'd7) begin
                            tx    <= 1'b1;      // stop bit
                            state <= S_STOP;
                        end else begin
                            tx      <= shreg[0];
                            shreg   <= {1'b0, shreg[7:1]};
                            bit_idx <= bit_idx + 3'd1;
                        end
                    end else cnt <= cnt + 16'd1;
                end

                S_STOP: begin
                    if (cnt == last) begin
                        cnt     <= 16'd0;
                        tx_done <= 1'b1;
                        state   <= S_IDLE;
                    end else cnt <= cnt + 16'd1;
                end
            endcase
        end
    end
endmodule
