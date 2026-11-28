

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
    wire internal_rst_n;
    reset_synchronizer u_reset (
        .clk(clk), .arst_n(rst_n), .srst_n(internal_rst_n));

    // ---------------- configuration ----------------
    wire [2:0]  mode;
    wire [15:0] baud_div, spi_clk_div, i2c_clk_div;
    wire        cpol, cpha;
    wire [6:0]  i2c_addr;
    wire        mode_wr, mode_err, cfg_rej, clr_status, fifo_flush;
    wire [15:0] status;
    wire        c_busy;
    wire        uart_rx_active, spi_rx_active, i2c_rx_active;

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

    wire selected_rx_active = mode_valid &&
        ((src_sel == 2'd0 && uart_rx_active) ||
         (src_sel == 2'd1 && spi_rx_active) ||
         (src_sel == 2'd2 && i2c_rx_active));
    wire cfg_lock = selected_rx_active || src_valid || !fifo_empty || c_busy ||
                    (mode_valid && sink_busy);

    config_register u_cfg (
        .clk(clk), .rst_n(internal_rst_n), .cfg_we(cfg_we), .cfg_addr(cfg_addr),
        .cfg_wdata(cfg_wdata), .cfg_rdata(cfg_rdata), .lock(cfg_lock), .status_in(status),
        .mode(mode), .baud_div(baud_div), .cpol(cpol), .cpha(cpha),
        .spi_clk_div(spi_clk_div), .i2c_addr(i2c_addr), .i2c_clk_div(i2c_clk_div),
        .mode_wr(mode_wr), .mode_err(mode_err), .cfg_rej(cfg_rej),
        .clr_status(clr_status), .fifo_flush(fifo_flush));

    fifo #(.WIDTH(8), .AW(3)) u_fifo (
        .clk(clk), .rst_n(internal_rst_n), .flush(fifo_flush),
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
        .clk(clk), .rst_n(internal_rst_n), .mode_valid(mode_valid),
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
        .clk(clk), .rst_n(internal_rst_n), .baud_div(baud_div), .rx(uart_rxd),
        .rx_data(uart_rx_data), .rx_valid(uart_rx_valid), .frame_err(uart_rx_err), .rx_active(uart_rx_active));

    uart_tx u_utx (
        .clk(clk), .rst_n(internal_rst_n), .baud_div(baud_div),
        .tx_start(uart_start), .tx_data(tx_data),
        .tx(uart_txd), .busy(uart_busy), .tx_done(uart_done));

    // ---------------- SPI ----------------
    spi_slave u_ss (
        .clk(clk), .rst_n(internal_rst_n), .cpol(cpol), .cpha(cpha),
        .sclk(spi_s_sclk), .mosi(spi_s_mosi), .cs_n(spi_s_cs_n), .miso(spi_s_miso),
        .tx_data(8'h00), .rx_data(spi_rx_data), .rx_valid(spi_rx_valid), .abort(spi_abort), .rx_active(spi_rx_active));

    spi_master u_sm (
        .clk(clk), .rst_n(internal_rst_n), .clk_div(spi_clk_div), .cpol(cpol), .cpha(cpha),
        .start(spi_start), .tx_data(tx_data),
        .sclk(spi_m_sclk), .mosi(spi_m_mosi), .cs_n(spi_m_cs_n), .miso(spi_m_miso),
        .rx_data(spi_m_rx), .busy(spi_busy), .done(spi_done));

    // ---------------- I2C ----------------
    i2c_master u_im (
        .clk(clk), .rst_n(internal_rst_n), .clk_div(i2c_clk_div),
        .start(i2c_start), .addr(i2c_addr), .wdata(tx_data),
        .scl_o(i2c_m_scl_o), .sda_o(i2c_m_sda_o), .sda_i(i2c_m_sda_i),
        .busy(i2c_busy), .done(i2c_done),
        .nack_addr(i2c_nack_a), .nack_data(i2c_nack_d));

    i2c_slave u_is (
        .clk(clk), .rst_n(internal_rst_n), .own_addr(i2c_addr), .rx_ready(i2c_rx_ready),
        .scl_i(i2c_s_scl_i), .sda_i(i2c_s_sda_i), .sda_o(i2c_s_sda_raw),
        .rx_data(i2c_rx_data), .rx_valid(i2c_rx_valid),
        .addr_hit(i2c_addr_hit), .nack_sent(i2c_nack_sent), .busy(i2c_s_busy), .rx_active(i2c_rx_active));
endmodule