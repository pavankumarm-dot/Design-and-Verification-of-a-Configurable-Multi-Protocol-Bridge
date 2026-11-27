`timescale 1ns/1ps
module coverage_probe(input logic clk, input logic select_bit, enable_bit, output logic result);
  logic previous;
  always @(posedge clk) begin
    previous <= select_bit ? enable_bit : result;
    if (select_bit && enable_bit) result <= 1;
    else result <= previous & 1'b0;
  end
endmodule

module tb_probe;
  bit clk, sel, en;
  wire result;
  string scenario;
  coverage_probe dut(clk, sel, en, result);
`ifdef SECOND_INSTANCE
  wire other_result;
  coverage_probe other(clk, ~sel, en, other_result);
`endif
  task automatic sample(input bit a, b);
    sel = a; en = b;
    #5 clk = 1;
    #5;
    if (result !== (a && b)) $fatal(1,"unexpected probe output");
`ifdef SECOND_INSTANCE
    if (other_result !== (!a && b)) $fatal(1,"unexpected second instance output");
`endif
    clk = 0;
  endtask
  initial begin
    if (!$value$plusargs("CASE=%s", scenario)) $fatal(1,"missing probe case");
    case (scenario)
      "low": begin sample(0,0); sample(1,0); end
      "high": begin sample(0,1); sample(1,1); end
      "all": begin sample(0,0); sample(1,0); sample(0,1); sample(1,1); sample(0,0); end
      default: $fatal(1,"unknown probe case");
    endcase
    $display("PROBE_PASS %s", scenario);
    $finish;
  end
endmodule

module tb_alternate;
  tb_probe inner();
endmodule
