`define CLK_NS 10

interface bridge_if (input logic clk);
    logic        rst_n;
    // configuration port
    logic        cfg_we;
    logic [2:0]  cfg_addr;
    logic [15:0] cfg_wdata;
    logic [15:0] cfg_rdata;
    // UART
    logic        uart_rxd;
    logic        uart_txd;
    // SPI source: external master (driver) -> bridge SPI slave
    logic        x_sclk, x_mosi, x_cs_n, x_miso;
    // SPI sink: bridge SPI master -> monitor
    logic        b_sclk, b_mosi, b_cs_n;
    // I2C bus B external-master drive (1 = release, 0 = pull low)
    logic        xm_scl_o, xm_sda_o;
    // sensed bus values (assigned in tb_top from the tri1 nets)
    logic        scl_a_s, sda_a_s, scl_b_s, sda_b_s;
    // external I2C target model on bus A
    logic [6:0]  ea_own;
    logic        ea_ready;
    logic        busy;

    clocking cb @(posedge clk);
        default input #1step output #1;
        output cfg_we, cfg_addr, cfg_wdata;
        input  cfg_rdata;
    endclocking
endinterface