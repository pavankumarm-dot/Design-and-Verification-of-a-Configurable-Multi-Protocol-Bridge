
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
