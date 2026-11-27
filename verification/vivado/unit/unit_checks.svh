
    int checks, failures;
    task automatic check(input logic ok, input string label);
        checks++;
        if (ok !== 1'b1) begin
            failures++;
            if (failures <= 20) $display("UNIT_FAIL %s at %0t",label,$time);
        end
    endtask
    task automatic result(input string name);
        if ($test$plusargs("INJECT_FAILURE")) check(0,"injected verdict failure");
        $display("UNIT_RESULT %s checks=%0d failures=%0d",name,checks,failures);
        $finish;
    endtask
