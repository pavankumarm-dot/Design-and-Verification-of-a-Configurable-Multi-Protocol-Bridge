`timescale 1ns/1ps
module tb_reset_synchronizer;
    bit clk, clock_running;
    logic arst_n = 1;
    wire srst_n;
    logic observed_reset;
    bit reset_seen;
    int unsigned qualifying_edges, checks, assertions, releases;
    time last_rising_edge;
    string trial = "positive";
    bit fault;

    reset_synchronizer dut(.clk(clk), .arst_n(arst_n), .srst_n(srst_n));

    always #5 clk = clock_running ? ~clk : 0;

    // Check the external contract using a count of qualifying clock edges.
    always @(posedge clk) last_rising_edge = $time;
    always @(posedge clk or negedge arst_n) begin
        if (!arst_n) begin
            reset_seen = 1;
            qualifying_edges = 0;
        end else if (reset_seen && qualifying_edges != 2) begin
            qualifying_edges++;
        end
    end

    always_comb begin
        observed_reset = srst_n;
        if (fault) observed_reset = trial == "transition" ? 0 : 1;
    end

    task automatic check_reset();
        if (reset_seen) begin
            checks++;
            if (observed_reset !== (arst_n && qualifying_edges == 2))
                $fatal(1, "RESET_SEQUENCE edges=%0d external=%b observed=%b",
                    qualifying_edges, arst_n, observed_reset);
        end
    endtask

    always @(posedge clk or arst_n) begin
        #1ps;
        check_reset();
    end

    always @(observed_reset) if (reset_seen) begin
        if (observed_reset === 1) begin
            releases++;
            if (!arst_n || last_rising_edge != $time)
                $fatal(1, "RESET_TRANSITION release without a qualifying edge");
        end else if (observed_reset !== 0 || arst_n) begin
            $fatal(1, "RESET_TRANSITION unexpected assertion or unknown");
        end
    end

    task automatic assert_reset();
        arst_n = 0;
        assertions++;
        #2ps;
        check_reset();
    endtask

    initial begin
        if ($value$plusargs("TRIAL=%s", trial)) begin end
        #2;
        if (trial == "missing") begin
            if (!reset_seen) $fatal(1, "RESET_MISSING no assertion observed");
        end
        assert_reset();
        #12;
        arst_n = 1;
        #21;
        check_reset();
        clock_running = 1;
        repeat (3) @(negedge clk);

        // Assert and release with the clock stopped after a successful release.
        clock_running = 0;
        #3;
        assert_reset();
        #7;
        arst_n = 1;
        #19;
        check_reset();
        clock_running = 1;
        repeat (3) @(negedge clk);

        for (int phase = 0; phase < 40; phase++) begin
            #2;
            assert_reset();
            repeat (6) @(negedge clk);
            #(1ps + phase * 250ps);
            arst_n = 1;
            if (trial == "premature") begin
                fault = 1;
                #2ps;
                check_reset();
            end
            repeat (3) @(negedge clk);
        end

        // Cancel a partially completed release, then reassert just after release.
        #2;
        assert_reset();
        #1;
        arst_n = 1;
        @(posedge clk);
        #2;
        assert_reset();
        #1;
        arst_n = 1;
        repeat (2) @(posedge clk);
        #2ps;
        if (trial == "transition") begin
            fault = 1;
            #2ps;
        end
        assert_reset();
        #1;
        arst_n = 1;
        repeat (3) @(negedge clk);
        if (assertions != 45 || releases != 44 || checks < 400)
            $fatal(1, "RESET_ACTIVATION assertions=%0d releases=%0d checks=%0d",
                assertions, releases, checks);
        $display("RESET_UNIT_PASS checks=%0d assertions=%0d releases=%0d",
            checks, assertions, releases);
        $finish;
    end

    initial #10000 $fatal(1, "Reset unit timeout");
endmodule
