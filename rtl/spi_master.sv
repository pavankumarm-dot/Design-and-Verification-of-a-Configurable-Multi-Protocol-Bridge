//=====================================================================
// spi_master.v : configurable CPOL/CPHA SPI master, 8-bit, MSB first
// clk_div = clk cycles per half SCLK period (>=1; use >=4 with spi_slave)
// start  : 1-cycle pulse, ignored while busy
// done   : 1-cycle pulse when transfer finished; rx_data valid then
//=====================================================================
module spi_master (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [15:0] clk_div,
    input  wire        cpol,
    input  wire        cpha,
    input  wire        start,
    input  wire [7:0]  tx_data,
    output reg         sclk,
    output reg         mosi,
    output reg         cs_n,
    input  wire        miso,
    output reg  [7:0]  rx_data,
    output wire        busy,
    output reg         done
);
    localparam [1:0] S_IDLE  = 2'd0,
                     S_SETUP = 2'd1,
                     S_XFER  = 2'd2,
                     S_END   = 2'd3;

    reg [1:0]  state;
    reg [15:0] cnt;
    reg [3:0]  edge_cnt;          // 0..15, even = leading, odd = trailing
    reg [7:0]  tx_sh, rx_sh;
    reg        cpha_l;

    wire [15:0] last    = clk_div - 16'd1;
    wire        leading = ~edge_cnt[0];
    assign busy = (state != S_IDLE);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state    <= S_IDLE;
            cnt      <= 16'd0;
            edge_cnt <= 4'd0;
            tx_sh    <= 8'd0;
            rx_sh    <= 8'd0;
            rx_data  <= 8'd0;
            cpha_l   <= 1'b0;
            sclk     <= 1'b0;
            mosi     <= 1'b0;
            cs_n     <= 1'b1;
            done     <= 1'b0;
        end else begin
            done <= 1'b0;
            case (state)
                S_IDLE: begin
                    sclk <= cpol;
                    cs_n <= 1'b1;
                    if (start) begin
                        cpha_l   <= cpha;
                        cs_n     <= (sclk != cpol);
                        cnt      <= 16'd0;
                        edge_cnt <= 4'd0;
                        if (!cpha) begin               // CPHA=0: bit 7 must be on MOSI before 1st edge
                            mosi  <= tx_data[7];
                            tx_sh <= {tx_data[6:0], 1'b0};
                        end else begin                 // CPHA=1: first bit is driven at 1st edge
                            tx_sh <= tx_data;
                        end
                        state <= S_SETUP;
                    end
                end

                S_SETUP: begin                         // CS-to-first-edge setup, one half period
                    if (cs_n) begin
                        // SCLK was aligned with CS high on the start edge.
                        cs_n <= 1'b0;
                    end else if (cnt == last) begin
                        cnt   <= 16'd0;
                        state <= S_XFER;
                    end else cnt <= cnt + 16'd1;
                end

                S_XFER: begin
                    if (cnt == last) begin
                        cnt      <= 16'd0;
                        sclk     <= ~sclk;
                        edge_cnt <= edge_cnt + 4'd1;
                        if (leading) begin
                            if (!cpha_l) rx_sh <= {rx_sh[6:0], miso};            // sample
                            else begin mosi <= tx_sh[7]; tx_sh <= {tx_sh[6:0], 1'b0}; end // drive
                        end else begin
                            if (!cpha_l) begin
                                if (edge_cnt != 4'd15) begin                     // drive
                                    mosi  <= tx_sh[7];
                                    tx_sh <= {tx_sh[6:0], 1'b0};
                                end
                            end else rx_sh <= {rx_sh[6:0], miso};                // sample
                        end
                        if (edge_cnt == 4'd15) state <= S_END;
                    end else cnt <= cnt + 16'd1;
                end

                S_END: begin                           // last-edge-to-CS-release hold
                    if (cnt == last) begin
                        cnt     <= 16'd0;
                        cs_n    <= 1'b1;
                        rx_data <= rx_sh;
                        done    <= 1'b1;
                        state   <= S_IDLE;
                    end else cnt <= cnt + 16'd1;
                end
            endcase
        end
    end
endmodule
