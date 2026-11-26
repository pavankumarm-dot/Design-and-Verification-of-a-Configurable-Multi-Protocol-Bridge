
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
