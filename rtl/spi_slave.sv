
//=====================================================================
// spi_slave.v : SPI slave, CPOL/CPHA configurable, 8-bit MSB first
// sclk/cs_n/mosi are treated as asynchronous (2-FF synchronizers).
// tx_data is loaded into the shift register when CS falls.
// rx_valid : 1-cycle pulse when a full byte was received
// abort    : 1-cycle pulse if CS was released mid-byte
//=====================================================================
module spi_slave (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       cpol,
    input  wire       cpha,
    input  wire       sclk,
    input  wire       mosi,
    input  wire       cs_n,
    output reg        miso,
    input  wire [7:0] tx_data,
    output reg  [7:0] rx_data,
    output reg        rx_valid,
    output wire       rx_active,
    output reg        abort
);
    (* ASYNC_REG = "TRUE" *) reg sclk_s1, sclk_s2;
    reg sclk_p;
    (* ASYNC_REG = "TRUE" *) reg cs_s1, cs_s2;
    reg cs_p;
    (* ASYNC_REG = "TRUE" *) reg mosi_s1, mosi_s2;
    reg [7:0] rx_sh, tx_sh;
    reg [3:0] bit_cnt;

    wire sclk_rise = sclk_s2 & ~sclk_p;
    wire sclk_fall = ~sclk_s2 & sclk_p;
    wire cs_fall   = ~cs_s2 & cs_p;
    wire cs_rise   =  cs_s2 & ~cs_p;
    wire active    = ~cs_s2;
    assign rx_active = active;

    wire leading   = cpol ? sclk_fall : sclk_rise;
    wire trailing  = cpol ? sclk_rise : sclk_fall;
    wire sample_now = active & (cpha ? trailing : leading);
    wire drive_now  = active & (cpha ? leading  : trailing);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sclk_s1 <= 1'b0; sclk_s2 <= 1'b0; sclk_p <= 1'b0;
            cs_s1   <= 1'b1; cs_s2   <= 1'b1; cs_p   <= 1'b1;
            mosi_s1 <= 1'b0; mosi_s2 <= 1'b0;
            rx_sh   <= 8'd0; tx_sh   <= 8'd0;
            bit_cnt <= 4'd0;
            miso    <= 1'b0;
            rx_data <= 8'd0;
            rx_valid<= 1'b0;
            abort   <= 1'b0;
        end else begin
            sclk_s1 <= sclk;    sclk_s2 <= sclk_s1;  sclk_p <= sclk_s2;
            cs_s1   <= cs_n;    cs_s2   <= cs_s1;    cs_p   <= cs_s2;
            mosi_s1 <= mosi;    mosi_s2 <= mosi_s1;
            rx_valid <= 1'b0;
            abort    <= 1'b0;

            if (cs_fall) begin
                bit_cnt <= 4'd0;
                if (!cpha) begin
                    miso  <= tx_data[7];
                    tx_sh <= {tx_data[6:0], 1'b0};
                end else begin
                    tx_sh <= tx_data;
                end
            end else if (cs_rise) begin
                if (bit_cnt != 4'd0) abort <= 1'b1;
                bit_cnt <= 4'd0;
                miso    <= 1'b0;
            end else begin
                if (sample_now) begin
                    rx_sh <= {rx_sh[6:0], mosi_s2};
                    if (bit_cnt == 4'd7) begin
                        rx_data  <= {rx_sh[6:0], mosi_s2};
                        rx_valid <= 1'b1;
                        bit_cnt  <= 4'd0;
                    end else bit_cnt <= bit_cnt + 4'd1;
                end
                if (drive_now) begin
                    miso  <= tx_sh[7];
                    tx_sh <= {tx_sh[6:0], 1'b0};
                end
            end
        end
    end
endmodule
