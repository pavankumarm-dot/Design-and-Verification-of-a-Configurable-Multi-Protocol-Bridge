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
    output reg         frame_err   // 1-cycle pulse, stop bit was not 1
);
    localparam [1:0] S_IDLE  = 2'd0,
                     S_START = 2'd1,
                     S_DATA  = 2'd2,
                     S_STOP  = 2'd3;

    reg        rx_m, rx_s;          // synchronizer
    reg [1:0]  state;
    reg [15:0] cnt;
    reg [2:0]  bit_idx;
    reg [7:0]  shreg;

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
    reg        cpol_l, cpha_l;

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
            cpol_l   <= 1'b0;
            cpha_l   <= 1'b0;
            sclk     <= cpol;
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
                        cpol_l   <= cpol;
                        cpha_l   <= cpha;
                        cs_n     <= 1'b0;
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
                    if (cnt == last) begin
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
    output reg        abort
);
    reg sclk_s1, sclk_s2, sclk_p;
    reg cs_s1,   cs_s2,   cs_p;
    reg mosi_s1, mosi_s2;
    reg [7:0] rx_sh, tx_sh;
    reg [3:0] bit_cnt;

    wire sclk_rise = sclk_s2 & ~sclk_p;
    wire sclk_fall = ~sclk_s2 & sclk_p;
    wire cs_fall   = ~cs_s2 & cs_p;
    wire cs_rise   =  cs_s2 & ~cs_p;
    wire active    = ~cs_s2;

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
    reg        sda_m, sda_s;        // input synchronizer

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

    reg scl_m, scl_s, scl_p;
    reg sda_m, sda_s, sda_p;
    reg [2:0] state;
    reg [3:0] bit_cnt;
    reg [7:0] sh;

    wire scl_rise  =  scl_s & ~scl_p;
    wire scl_fall  = ~scl_s &  scl_p;
    wire start_det =  scl_s &  sda_p & ~sda_s;   // SDA falls while SCL high
    wire stop_det  =  scl_s & ~sda_p &  sda_s;   // SDA rises while SCL high
    assign busy = (state != S_IDLE);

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
//=====================================================================
// fifo.v : synchronous FIFO, first-word-fall-through, DEPTH = 2**AW
// overflow  : wr_en while full (write dropped)
// underflow : rd_en while empty (ignored)
// flush     : synchronous clear, wins over read/write
//=====================================================================
module fifo #(
    parameter WIDTH = 8,
    parameter AW    = 3
)(
    input  wire             clk,
    input  wire             rst_n,
    input  wire             flush,
    input  wire             wr_en,
    input  wire [WIDTH-1:0] wr_data,
    input  wire             rd_en,
    output wire [WIDTH-1:0] rd_data,
    output wire             full,
    output wire             empty,
    output wire [AW:0]      count,
    output wire             overflow,
    output wire             underflow
);
    localparam DEPTH = 1 << AW;

    reg [WIDTH-1:0] mem [0:DEPTH-1];
    reg [AW:0]      wr_ptr, rd_ptr;

    assign count    = wr_ptr - rd_ptr;
    assign full     = count[AW];
    assign empty    = (wr_ptr == rd_ptr);
    assign rd_data  = mem[rd_ptr[AW-1:0]];

    wire do_wr = wr_en && !full;
    wire do_rd = rd_en && !empty;

    assign overflow  = wr_en && full  && !flush;
    assign underflow = rd_en && empty && !flush;

    always @(posedge clk)
        if (do_wr && !flush) mem[wr_ptr[AW-1:0]] <= wr_data;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr <= {(AW+1){1'b0}};
            rd_ptr <= {(AW+1){1'b0}};
        end else if (flush) begin
            wr_ptr <= {(AW+1){1'b0}};
            rd_ptr <= {(AW+1){1'b0}};
        end else begin
            if (do_wr) wr_ptr <= wr_ptr + 1'b1;
            if (do_rd) rd_ptr <= rd_ptr + 1'b1;
        end
    end
endmodule

//=====================================================================
// config_register.v : bridge configuration + status read port
// lock       : registers 0..5 cannot be written while 1
// pulses are combinational decodes of the write port (valid while cfg_we=1)
//=====================================================================
module config_register (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        cfg_we,
    input  wire [2:0]  cfg_addr,
    input  wire [15:0] cfg_wdata,
    output reg  [15:0] cfg_rdata,
    input  wire        lock,
    input  wire [15:0] status_in,
    output reg  [2:0]  mode,
    output reg  [15:0] baud_div,
    output reg         cpol,
    output reg         cpha,
    output reg  [15:0] spi_clk_div,
    output reg  [6:0]  i2c_addr,
    output reg  [15:0] i2c_clk_div,
    output wire        mode_wr,       // accepted MODE write
    output wire        mode_err,      // accepted MODE write with mode 110/111
    output wire        cfg_rej,       // rejected write (lock, bad divider, read-only)
    output wire        clr_status,    // CTRL bit0
    output wire        fifo_flush     // CTRL bit1 or accepted MODE write
);
    localparam [2:0] A_MODE = 3'd0, A_BAUD = 3'd1, A_SPI = 3'd2, A_SPIDIV = 3'd3,
                     A_I2CADDR = 3'd4, A_I2CDIV = 3'd5, A_CTRL = 3'd6, A_STATUS = 3'd7;

    wire lockable = (cfg_addr <= A_I2CDIV);
    wire div_addr = (cfg_addr == A_BAUD) || (cfg_addr == A_SPIDIV) || (cfg_addr == A_I2CDIV);

    wire rej_lock = cfg_we && lock && lockable;
    wire rej_val  = cfg_we && div_addr && (cfg_wdata < 16'd4);
    wire rej_ro   = cfg_we && (cfg_addr == A_STATUS);

    assign cfg_rej = rej_lock | rej_val | rej_ro;
    wire   wr_ok   = cfg_we & ~cfg_rej;

    assign mode_wr    = wr_ok && (cfg_addr == A_MODE);
    assign mode_err   = mode_wr && (cfg_wdata[2:0] >= 3'd6);
    assign clr_status = wr_ok && (cfg_addr == A_CTRL) && cfg_wdata[0];
    assign fifo_flush = mode_wr || (wr_ok && (cfg_addr == A_CTRL) && cfg_wdata[1]);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mode        <= 3'd0;
            baud_div    <= 16'd16;
            cpol        <= 1'b0;
            cpha        <= 1'b0;
            spi_clk_div <= 16'd8;
            i2c_addr    <= 7'h42;
            i2c_clk_div <= 16'd8;
        end else if (wr_ok) begin
            case (cfg_addr)
                A_MODE:    mode        <= cfg_wdata[2:0];
                A_BAUD:    baud_div    <= cfg_wdata;
                A_SPI:     begin cpol <= cfg_wdata[0]; cpha <= cfg_wdata[1]; end
                A_SPIDIV:  spi_clk_div <= cfg_wdata;
                A_I2CADDR: i2c_addr    <= cfg_wdata[6:0];
                A_I2CDIV:  i2c_clk_div <= cfg_wdata;
                default: ;
            endcase
        end
    end

    always @(*) begin
        case (cfg_addr)
            A_MODE:    cfg_rdata = {13'd0, mode};
            A_BAUD:    cfg_rdata = baud_div;
            A_SPI:     cfg_rdata = {14'd0, cpha, cpol};
            A_SPIDIV:  cfg_rdata = spi_clk_div;
            A_I2CADDR: cfg_rdata = {9'd0, i2c_addr};
            A_I2CDIV:  cfg_rdata = i2c_clk_div;
            A_STATUS:  cfg_rdata = status_in;
            default:   cfg_rdata = 16'd0;
        endcase
    end
endmodule

//=====================================================================
// protocol_router.v : mode -> source/sink selection (combinational)
// Source encoding / sink encoding: 0 = UART, 1 = SPI, 2 = I2C
//=====================================================================
module protocol_router (
    input  wire [2:0] mode,
    // source side
    input  wire       uart_rx_valid,
    input  wire [7:0] uart_rx_data,
    input  wire       uart_rx_err,
    input  wire       spi_rx_valid,
    input  wire [7:0] spi_rx_data,
    input  wire       i2c_rx_valid,
    input  wire [7:0] i2c_rx_data,
    input  wire       fifo_full,
    output reg        src_valid,
    output reg  [7:0] src_data,
    output reg        src_err,
    output wire       rej_activity,    // source activity while mode is 110/111
    output wire       i2c_rx_ready,
    // sink side
    input  wire       sink_start,
    output wire       uart_start,
    output wire       spi_start,
    output wire       i2c_start,
    input  wire       uart_busy,
    input  wire       spi_busy,
    input  wire       i2c_busy,
    input  wire       uart_done,
    input  wire       spi_done,
    input  wire       i2c_done,
    input  wire       i2c_nack,
    output reg        sink_busy,
    output reg        sink_done,
    output reg        sink_nack,
    output wire       mode_valid,
    output reg  [1:0] src_sel,
    output reg  [1:0] sink_sel
);
    localparam [1:0] P_UART = 2'd0, P_SPI = 2'd1, P_I2C = 2'd2;

    assign mode_valid = (mode <= 3'd5);

    always @(*) begin
        case (mode)
            3'b000:  begin src_sel = P_UART; sink_sel = P_SPI;  end
            3'b001:  begin src_sel = P_SPI;  sink_sel = P_UART; end
            3'b010:  begin src_sel = P_UART; sink_sel = P_I2C;  end
            3'b011:  begin src_sel = P_I2C;  sink_sel = P_UART; end
            3'b100:  begin src_sel = P_SPI;  sink_sel = P_I2C;  end
            3'b101:  begin src_sel = P_I2C;  sink_sel = P_SPI;  end
            default: begin src_sel = P_UART; sink_sel = P_UART; end  // unused, gated by mode_valid
        endcase
    end

    always @(*) begin
        src_valid = 1'b0; src_data = 8'd0; src_err = 1'b0;
        if (mode_valid) begin
            case (src_sel)
                P_UART: begin src_valid = uart_rx_valid; src_data = uart_rx_data; src_err = uart_rx_err; end
                P_SPI:  begin src_valid = spi_rx_valid;  src_data = spi_rx_data;  end
                P_I2C:  begin src_valid = i2c_rx_valid;  src_data = i2c_rx_data;  end
                default: ;
            endcase
        end
    end

    assign rej_activity = !mode_valid && (uart_rx_valid | spi_rx_valid | i2c_rx_valid);
    assign i2c_rx_ready = mode_valid && (src_sel == P_I2C) && !fifo_full;

    assign uart_start = sink_start && mode_valid && (sink_sel == P_UART);
    assign spi_start  = sink_start && mode_valid && (sink_sel == P_SPI);
    assign i2c_start  = sink_start && mode_valid && (sink_sel == P_I2C);

    always @(*) begin
        case (sink_sel)
            P_UART: begin sink_busy = uart_busy; sink_done = uart_done; sink_nack = 1'b0;     end
            P_SPI:  begin sink_busy = spi_busy;  sink_done = spi_done;  sink_nack = 1'b0;     end
            P_I2C:  begin sink_busy = i2c_busy;  sink_done = i2c_done;  sink_nack = i2c_nack; end
            default:begin sink_busy = 1'b0;      sink_done = 1'b0;      sink_nack = 1'b0;     end
        endcase
    end
endmodule

//=====================================================================
// bridge_controller.v : pops FIFO, starts the selected sink, waits for
// done, keeps sticky status flags.
//=====================================================================
module bridge_controller (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        mode_valid,
    input  wire        fifo_empty,
    input  wire        fifo_full,
    input  wire [3:0]  fifo_count,
    output wire        fifo_rd,
    input  wire [7:0]  fifo_rd_data,
    input  wire        cfg_we,          // blocks a pop for that cycle
    input  wire        flush,           // blocks a pop for that cycle
    input  wire        mode_err,
    input  wire        rej_activity,
    input  wire        cfg_rej,
    input  wire        fifo_ovf,
    input  wire        src_err,
    input  wire        clr_status,
    input  wire        sink_busy,
    input  wire        sink_done,
    input  wire        sink_nack,
    output wire        sink_start,
    output reg  [7:0]  tx_data,
    output wire        busy,
    output reg         xfer_done,       // 1-cycle pulse per finished transfer
    output wire [15:0] status
);
    localparam [1:0] C_IDLE = 2'd0, C_START = 2'd1, C_WAIT = 2'd2;

    reg [1:0] state;
    reg err_mode, err_cfg, err_ovf, err_nack, err_frame;

    wire go = mode_valid && !fifo_empty && !sink_busy && !cfg_we && !flush;

    assign fifo_rd    = (state == C_IDLE) && go;
    assign sink_start = (state == C_START);
    assign busy       = (state != C_IDLE);

    assign status = {4'd0, fifo_count, err_frame, err_nack, err_ovf, err_cfg, err_mode,
                     fifo_full, fifo_empty, busy};

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= C_IDLE; tx_data <= 8'd0; xfer_done <= 1'b0;
            err_mode <= 1'b0; err_cfg <= 1'b0; err_ovf <= 1'b0;
            err_nack <= 1'b0; err_frame <= 1'b0;
        end else begin
            xfer_done <= 1'b0;

            if (clr_status) begin
                err_mode <= 1'b0; err_cfg <= 1'b0; err_ovf <= 1'b0;
                err_nack <= 1'b0; err_frame <= 1'b0;
            end
            if (mode_err | rej_activity) err_mode  <= 1'b1;   // events win over clear
            if (cfg_rej)                 err_cfg   <= 1'b1;
            if (fifo_ovf)                err_ovf   <= 1'b1;
            if (src_err)                 err_frame <= 1'b1;

            case (state)
                C_IDLE: if (go) begin
                    tx_data <= fifo_rd_data;
                    state   <= C_START;
                end
                C_START: state <= C_WAIT;
                C_WAIT: if (sink_done) begin
                    xfer_done <= 1'b1;
                    if (sink_nack) err_nack <= 1'b1;
                    state <= C_IDLE;
                end
                default: state <= C_IDLE;
            endcase
        end
    end
endmodule


module bridge_top (
    input  wire        clk,
    input  wire        rst_n,
    // configuration / status port
    input  wire        cfg_we,
    input  wire [2:0]  cfg_addr,
    input  wire [15:0] cfg_wdata,
    output wire [15:0] cfg_rdata,
    // UART
    input  wire        uart_rxd,
    output wire        uart_txd,
    // SPI slave (bridge is the target)
    input  wire        spi_s_sclk,
    input  wire        spi_s_mosi,
    input  wire        spi_s_cs_n,
    output wire        spi_s_miso,
    // SPI master (bridge drives the bus)
    output wire        spi_m_sclk,
    output wire        spi_m_mosi,
    output wire        spi_m_cs_n,
    input  wire        spi_m_miso,
    // I2C master (bridge drives bus A)
    output wire        i2c_m_scl_o,
    output wire        i2c_m_sda_o,
    input  wire        i2c_m_sda_i,
    // I2C slave (bridge is the target on bus B)
    input  wire        i2c_s_scl_i,
    input  wire        i2c_s_sda_i,
    output wire        i2c_s_sda_o,
    output wire        busy
);
    // ---------------- configuration ----------------
    wire [2:0]  mode;
    wire [15:0] baud_div, spi_clk_div, i2c_clk_div;
    wire        cpol, cpha;
    wire [6:0]  i2c_addr;
    wire        mode_wr, mode_err, cfg_rej, clr_status, fifo_flush;
    wire [15:0] status;
    wire        c_busy;

    // ---------------- source engines ----------------
    wire [7:0]  uart_rx_data, spi_rx_data, i2c_rx_data;
    wire        uart_rx_valid, uart_rx_err, spi_rx_valid, i2c_rx_valid;
    wire        spi_abort, i2c_addr_hit, i2c_nack_sent, i2c_s_busy, i2c_s_sda_raw;

    // ---------------- sink engines ----------------
    wire        uart_start, spi_start, i2c_start;
    wire        uart_busy, spi_busy, i2c_busy;
    wire        uart_done, spi_done, i2c_done;
    wire        i2c_nack_a, i2c_nack_d, i2c_nack;
    wire [7:0]  spi_m_rx;

    // ---------------- router / fifo / controller ----------------
    wire        src_valid, src_err, rej_activity, i2c_rx_ready, mode_valid;
    wire [7:0]  src_data;
    wire [1:0]  src_sel, sink_sel;
    wire        sink_busy, sink_done, sink_nack, sink_start;
    wire [7:0]  fifo_rdata, tx_data;
    wire        fifo_full, fifo_empty, fifo_ovf, fifo_unf, fifo_rd, xfer_done;
    wire [3:0]  fifo_count;

    assign i2c_nack = i2c_nack_a | i2c_nack_d;
    assign busy     = c_busy;

    // I2C address-ACK gate: only pull SDA when I2C is the selected source
    wire i2c_src_en = mode_valid && (src_sel == 2'd2);
    assign i2c_s_sda_o = i2c_s_sda_raw | ~i2c_src_en;

    config_register u_cfg (
        .clk(clk), .rst_n(rst_n), .cfg_we(cfg_we), .cfg_addr(cfg_addr),
        .cfg_wdata(cfg_wdata), .cfg_rdata(cfg_rdata), .lock(c_busy), .status_in(status),
        .mode(mode), .baud_div(baud_div), .cpol(cpol), .cpha(cpha),
        .spi_clk_div(spi_clk_div), .i2c_addr(i2c_addr), .i2c_clk_div(i2c_clk_div),
        .mode_wr(mode_wr), .mode_err(mode_err), .cfg_rej(cfg_rej),
        .clr_status(clr_status), .fifo_flush(fifo_flush));

    fifo #(.WIDTH(8), .AW(3)) u_fifo (
        .clk(clk), .rst_n(rst_n), .flush(fifo_flush),
        .wr_en(src_valid), .wr_data(src_data),
        .rd_en(fifo_rd), .rd_data(fifo_rdata),
        .full(fifo_full), .empty(fifo_empty), .count(fifo_count),
        .overflow(fifo_ovf), .underflow(fifo_unf));

    protocol_router u_rt (
        .mode(mode),
        .uart_rx_valid(uart_rx_valid), .uart_rx_data(uart_rx_data), .uart_rx_err(uart_rx_err),
        .spi_rx_valid(spi_rx_valid),   .spi_rx_data(spi_rx_data),
        .i2c_rx_valid(i2c_rx_valid),   .i2c_rx_data(i2c_rx_data),
        .fifo_full(fifo_full),
        .src_valid(src_valid), .src_data(src_data), .src_err(src_err),
        .rej_activity(rej_activity), .i2c_rx_ready(i2c_rx_ready),
        .sink_start(sink_start),
        .uart_start(uart_start), .spi_start(spi_start), .i2c_start(i2c_start),
        .uart_busy(uart_busy), .spi_busy(spi_busy), .i2c_busy(i2c_busy),
        .uart_done(uart_done), .spi_done(spi_done), .i2c_done(i2c_done),
        .i2c_nack(i2c_nack),
        .sink_busy(sink_busy), .sink_done(sink_done), .sink_nack(sink_nack),
        .mode_valid(mode_valid), .src_sel(src_sel), .sink_sel(sink_sel));

    bridge_controller u_ctl (
        .clk(clk), .rst_n(rst_n), .mode_valid(mode_valid),
        .fifo_empty(fifo_empty), .fifo_full(fifo_full), .fifo_count(fifo_count),
        .fifo_rd(fifo_rd), .fifo_rd_data(fifo_rdata),
        .cfg_we(cfg_we), .flush(fifo_flush),
        .mode_err(mode_err), .rej_activity(rej_activity), .cfg_rej(cfg_rej),
        .fifo_ovf(fifo_ovf), .src_err(src_err), .clr_status(clr_status),
        .sink_busy(sink_busy), .sink_done(sink_done), .sink_nack(sink_nack),
        .sink_start(sink_start), .tx_data(tx_data), .busy(c_busy),
        .xfer_done(xfer_done), .status(status));

    // ---------------- UART ----------------
    uart_rx u_urx (
        .clk(clk), .rst_n(rst_n), .baud_div(baud_div), .rx(uart_rxd),
        .rx_data(uart_rx_data), .rx_valid(uart_rx_valid), .frame_err(uart_rx_err));

    uart_tx u_utx (
        .clk(clk), .rst_n(rst_n), .baud_div(baud_div),
        .tx_start(uart_start), .tx_data(tx_data),
        .tx(uart_txd), .busy(uart_busy), .tx_done(uart_done));

    // ---------------- SPI ----------------
    spi_slave u_ss (
        .clk(clk), .rst_n(rst_n), .cpol(cpol), .cpha(cpha),
        .sclk(spi_s_sclk), .mosi(spi_s_mosi), .cs_n(spi_s_cs_n), .miso(spi_s_miso),
        .tx_data(8'h00), .rx_data(spi_rx_data), .rx_valid(spi_rx_valid), .abort(spi_abort));

    spi_master u_sm (
        .clk(clk), .rst_n(rst_n), .clk_div(spi_clk_div), .cpol(cpol), .cpha(cpha),
        .start(spi_start), .tx_data(tx_data),
        .sclk(spi_m_sclk), .mosi(spi_m_mosi), .cs_n(spi_m_cs_n), .miso(spi_m_miso),
        .rx_data(spi_m_rx), .busy(spi_busy), .done(spi_done));

    // ---------------- I2C ----------------
    i2c_master u_im (
        .clk(clk), .rst_n(rst_n), .clk_div(i2c_clk_div),
        .start(i2c_start), .addr(i2c_addr), .wdata(tx_data),
        .scl_o(i2c_m_scl_o), .sda_o(i2c_m_sda_o), .sda_i(i2c_m_sda_i),
        .busy(i2c_busy), .done(i2c_done),
        .nack_addr(i2c_nack_a), .nack_data(i2c_nack_d));

    i2c_slave u_is (
        .clk(clk), .rst_n(rst_n), .own_addr(i2c_addr), .rx_ready(i2c_rx_ready),
        .scl_i(i2c_s_scl_i), .sda_i(i2c_s_sda_i), .sda_o(i2c_s_sda_raw),
        .rx_data(i2c_rx_data), .rx_valid(i2c_rx_valid),
        .addr_hit(i2c_addr_hit), .nack_sent(i2c_nack_sent), .busy(i2c_s_busy));
endmodule