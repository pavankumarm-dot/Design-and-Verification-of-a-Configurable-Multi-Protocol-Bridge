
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
