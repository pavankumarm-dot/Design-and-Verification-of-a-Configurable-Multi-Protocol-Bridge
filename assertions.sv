module bridge_sva (
    input logic        clk,
    input logic        rst_n,
    input logic [2:0]  mode,
    input logic        mode_valid,
    input logic        src_valid,
    input logic        rej_activity,
    input logic        err_mode_q,
    input logic        uart_start, spi_start, i2c_start, sink_start,
    input logic        sink_busy, xfer_done,
    input logic        fifo_full, fifo_empty,
    input logic [3:0]  fifo_count,
    input logic        fifo_rd, fifo_ovf, fifo_unf,
    input logic        c_busy,
    input logic        uart_txd,
    input logic        b_cs_n, b_sclk, cpol,
    input logic        bm_scl_o, bm_sda_o,
    input logic        scl_a, sda_a,
    input logic [2:0]  i2c_m_state,
    input logic        i2c_src_en,
    input logic        bs_sda_o
);
    localparam int MAX_LAT = 20000;    // clocks allowed from sink_start to xfer_done
    localparam [2:0] I2C_S_START = 3'd1, I2C_S_STOP = 3'd6;

    int    fails    [12];
    int    pass_cnt [12];
    int    hits     [12];
    string names    [12];
    int    cycles    = 0;
    int    canary    = 0;
    int    neg_fails = 0;
    bit    neg_en;

    initial begin
        neg_en = $test$plusargs("NEG_CTRL");   // off by default; +NEG_CTRL turns the self-test on
        for (int i = 0; i < 12; i++) begin fails[i] = 0; pass_cnt[i] = 0; hits[i] = 0; end
        names[0]  = "reset: outputs idle";
        names[1]  = "invalid mode: no start/write";
        names[2]  = "FIFO flag invariants (hits = FIFO full)";
        names[3]  = "FIFO: no underflow";
        names[4]  = "FIFO: overflow implies full";
        names[5]  = "sink_start -> xfer_done";
        names[6]  = "sink idle at start";
        names[7]  = "I2C SDA stable while SCL high";
        names[8]  = "SPI SCLK idle = CPOL at CS edges";
        names[9]  = "UART start bit after start";
        names[10] = "I2C ACK gate (bus B)";
        names[11] = "rej_activity -> err_mode";
    end

    // Antecedent hit counters: plain code, independent of the assertion engine
    logic rst_prev = 1'b1, cs_prev = 1'b1, sda_prev = 1'b1;
    always @(posedge clk) begin
        cycles <= cycles + 1;
        if (!rst_n && !rst_prev)                        hits[0]++;
        if (rst_n) begin
            if (!mode_valid)                            hits[1]++;
            if (fifo_full)                              hits[2]++;
            if (fifo_rd)                                hits[3]++;
            if (fifo_ovf)                               hits[4]++;
            if (sink_start)                             hits[5]++;
            if (sink_start)                             hits[6]++;
            if (scl_a && (sda_a !== sda_prev))          hits[7]++;
            if ((b_cs_n !== cs_prev))                   hits[8]++;
            if (uart_start)                             hits[9]++;
            if (!i2c_src_en)                            hits[10]++;
            if (rej_activity)                           hits[11]++;
        end
        rst_prev <= rst_n;
        cs_prev  <= b_cs_n;
        sda_prev <= sda_a;
    end

    cv_canary: cover property (@(posedge clk) 1'b1) canary++;

    // Negative control: deliberately wrong, only active with +NEG_CTRL.
    neg_ctrl: assert property (@(posedge clk) disable iff (!rst_n || !neg_en) !sink_start)
        else neg_fails++;

    a1: assert property (@(posedge clk) (!rst_n && $past(!rst_n)) |->
            (uart_txd && b_cs_n && bm_scl_o && bm_sda_o && fifo_empty && !c_busy))
        pass_cnt[0]++; else fails[0]++;

    a2: assert property (@(posedge clk) disable iff (!rst_n)
            !mode_valid |-> !(uart_start || spi_start || i2c_start || src_valid))
        pass_cnt[1]++; else fails[1]++;

    a3: assert property (@(posedge clk) disable iff (!rst_n)
            (fifo_count <= 4'd8) && !(fifo_full && fifo_empty) &&
            ((fifo_count == 4'd0) == fifo_empty) && ((fifo_count == 4'd8) == fifo_full))
        pass_cnt[2]++; else fails[2]++;

    a4: assert property (@(posedge clk) disable iff (!rst_n)
            !fifo_unf && !(fifo_rd && fifo_empty))
        pass_cnt[3]++; else fails[3]++;

    a5: assert property (@(posedge clk) disable iff (!rst_n) fifo_ovf |-> fifo_full)
        pass_cnt[4]++; else fails[4]++;

    a6: assert property (@(posedge clk) disable iff (!rst_n)
            sink_start |-> ##[1:MAX_LAT] xfer_done)
        pass_cnt[5]++; else fails[5]++;

    a7: assert property (@(posedge clk) disable iff (!rst_n) sink_start |-> !sink_busy)
        pass_cnt[6]++; else fails[6]++;

    a8: assert property (@(posedge clk) disable iff (!rst_n)
            (scl_a && $changed(sda_a)) |-> (i2c_m_state == I2C_S_START || i2c_m_state == I2C_S_STOP))
        pass_cnt[7]++; else fails[7]++;

    a9: assert property (@(posedge clk) disable iff (!rst_n)
            ($fell(b_cs_n) || $rose(b_cs_n)) |-> (b_sclk == cpol))
        pass_cnt[8]++; else fails[8]++;

    a10: assert property (@(posedge clk) disable iff (!rst_n) uart_start |=> !uart_txd)
        pass_cnt[9]++; else fails[9]++;

    a11: assert property (@(posedge clk) disable iff (!rst_n) !i2c_src_en |-> bs_sda_o)
        pass_cnt[10]++; else fails[10]++;

    a12: assert property (@(posedge clk) disable iff (!rst_n) rej_activity |=> err_mode_q)
        pass_cnt[11]++; else fails[11]++;

    // Report: failures + vacuous assertions + dead-engine check
    function automatic int report();
        int total = 0;
        int vac   = 0;
        bit engine_ok = neg_en ? (neg_fails > 0) : (pass_cnt[3] > cycles/2);
        $display("---------------- ASSERTION SUMMARY ----------------");
        $display("clocks (plain code)=%0d  canary cover=%0d  negative-control failures=%0d (sink_start events=%0d)",
                 cycles, canary, neg_fails, hits[5]);
        if (engine_ok) $display("engine self-test: PASS (%s)",
                                neg_en ? "negative control fired" : "A4 evaluated on most clocks");
        else           $display("engine self-test: FAIL - assertions are not being evaluated; every failures=0 below is meaningless");
        for (int i = 0; i < 12; i++) begin
            total += fails[i];
            if (hits[i] == 0) vac++;
            $display("A%-2d %-40s passes=%-6d antecedent_hits=%-6d failures=%0d%s",
                     i+1, names[i], pass_cnt[i], hits[i], fails[i],
                     (hits[i] == 0) ? "  <-- never exercised (vacuous)" : "");
        end
        $display("total assertion failures = %0d", total);
        $display("vacuous assertions = %0d (each counts against the verdict)", vac);
        total += vac;
        if (!engine_ok) total++;
        return total;
    endfunction
endmodule