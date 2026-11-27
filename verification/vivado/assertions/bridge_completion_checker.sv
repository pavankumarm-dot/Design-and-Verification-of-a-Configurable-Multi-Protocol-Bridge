module bridge_completion_checker(
    input logic clk,rst_n,
    input logic start, complete,
    input logic [2:0] route,
    input logic [15:0] baud_div, spi_div, i2c_div,
    input logic spi_needs_alignment, addr_nack,
    input logic [2:0] engine_done
);
    longint unsigned cycle=0, launched_at=0, limit=0, short_limit=0;
    longint unsigned enabled=0, created=0, completed=0, cancelled=0, expired=0, errors=0;
    bit pending=0;
    logic [2:0] owner=0, previous_done=0, captured_route=0;

    function automatic logic [2:0] destination(input logic [2:0] mode);
        case(mode)
            0,5:return 3'b010;
            1,3:return 3'b001;
            2,4:return 3'b100;
            default:return 3'b000;
        endcase
    endfunction

    task automatic fail(input string id);
        errors++;
        $display("ASSERT_FAIL %s cycle=%0d route=%0d",id,cycle,captured_route);
    endtask

    always @(posedge clk or negedge rst_n) begin
        if(!rst_n) begin
            if(pending) cancelled++;
            pending=0;
            previous_done=0;
        end else begin
            cycle++;
            enabled++;
            if(pending && owner==3'b100 && addr_nack) limit=short_limit;
            if(complete) begin
                if(!pending) fail("D_UNEXPECTED");
                else if(previous_done!==owner) fail("D_DESTINATION");
                else if(cycle-launched_at>limit) fail("D_LATE");
                else begin
                    completed++;
                    if($test$plusargs("DEADLINE_TRACE"))
                        $display("DEADLINE_SAMPLE,%0d,%0d,%0d",captured_route,cycle-launched_at,limit);
                end
                if(pending && ((previous_done!==owner) || cycle-launched_at>limit)) expired++;
                pending=0;
            end else if(pending && cycle-launched_at>limit) begin
                fail("D_MISSING");
                expired++;
                pending=0;
            end
            if(start) begin
                if(pending || destination(route)==0) fail("D_START");
                else begin
                    owner=destination(route);
                    captured_route=route;
                    case(owner)
                        3'b001:limit=64'd10*baud_div+2;
                        3'b010:limit=64'd18*spi_div+2+64'(spi_needs_alignment);
                        3'b100:limit=64'd80*i2c_div+2;
                        default:limit=0;
                    endcase
                    short_limit=64'd44*i2c_div+2;
                    launched_at=cycle;
                    created++;
                    pending=1;
                end
            end
            previous_done=engine_done;
        end
    end
    final $display("DEADLINE_REPORT enabled=%0d created=%0d completed=%0d cancelled=%0d expired=%0d outstanding=%0d failures=%0d",
                    enabled,created,completed,cancelled,expired,pending,errors);
endmodule
