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
