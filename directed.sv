// Directed error / boundary / reset / configuration scenarios.
class directed_errors;
    environment       env;
    virtual bridge_if vif;
    int               n_extra  = 0;     // expectations added on top of the generator's count
    int               n_checks = 0;

    function new(environment env);
        this.env = env;
        this.vif = env.vif;
    endfunction

    function void chk(bit c, string msg);
        n_checks++;
        if (!c) begin env.drv.errors++; $display("  DIR FAIL: %s", msg); end
    endfunction

    function int errs();
        return env.drv.errors + env.scb.errors;
    endfunction

    function transaction mk(int mode, bit [7:0] data, int baud, int sdiv, int idiv, bit [6:0] addr);
        transaction t;
        t = new();
        t.mode = mode; t.data = data; t.baud = baud; t.sdiv = sdiv; t.idiv = idiv; t.addr = addr;
        t.cpol = 0; t.cpha = 0;
        t.set_sink();
        return t;
    endfunction

    task expect_txn(transaction t);
        n_extra++;
        t.id = env.gen.count + n_extra;
        env.drv2scb.put(t);
    endtask

    // Wait for every expectation so far to be checked, then give duplicates time to appear.
    task settle();
        int k = 0;
        while (env.scb.checked < env.gen.count + n_extra && k < 200000) begin
            repeat (10) @(posedge vif.clk);
            k++;
        end
        chk(k < 200000, "settle: all expected transactions were observed");
        repeat (300) @(posedge vif.clk);
    endtask

    // A normal successful transfer in the configuration currently held by the driver
    task send_normal(int mode, bit [7:0] d);
        transaction t;
        bit na, nd;
        t = mk(mode, d, env.cfg.baud, env.cfg.sdiv, env.cfg.idiv, env.cfg.addr);
        expect_txn(t);
        case (mode)
            0, 2:    env.drv.uart_send(d);
            1, 4:    env.drv.spi_send(d);
            default: env.drv.i2c_write(t.addr, d, na, nd);
        endcase
        env.drv.wait_idle();
    endtask

    // UART frame whose stop bit is low for 7/8 of a bit, followed by two idle bits
    task uart_badstop(bit [7:0] d);
        int bit_ns = env.cfg.baud * `CLK_NS;
        @(negedge vif.clk);
        vif.uart_rxd = 1'b0; #(bit_ns);
        for (int i = 0; i < 8; i++) begin vif.uart_rxd = d[i]; #(bit_ns); end
        vif.uart_rxd = 1'b0; #(bit_ns * 7 / 8);
        vif.uart_rxd = 1'b1; #(bit_ns * 2);
    endtask

    // ---------------- reserved / invalid modes ----------------
    task sc_invalid(int m, err_e kind);
        transaction t;
        bit [15:0] st;
        bit na, nd;
        int e0, o0;
        $display("[DIR] invalid mode %0d", m);
        settle();
        e0 = errs();
        t = mk(m, 8'hC1, 16, 8, 8, 7'h42);
        env.drv.apply_cfg(t);
        env.drv.cfg_read(3'd7, st);
        chk(st === 16'h0002, $sformatf("mode %0d: status clean before stimulus", m));
        o0 = env.scb.n_obs;
        env.drv.uart_send(8'hC1);
        env.drv.spi_send(8'hC2);
        env.drv.i2c_write(7'h42, 8'hC3, na, nd);
        chk(na === 1'b1, $sformatf("mode %0d: I2C address NACKed", m));
        repeat (50) @(posedge vif.clk);
        env.drv.cfg_read(3'd7, st);
        chk(st === 16'h000A, $sformatf("mode %0d: err_mode set, FIFO empty, idle", m));
        settle();
        chk(env.scb.n_obs === o0, $sformatf("mode %0d: no sink activity observed", m));
        env.drv.cfg_write(3'd6, 16'd1);
        if (errs() == e0) env.cov.sample_err(kind);
    endtask

    // ---------------- I2C address NACK ----------------
    task sc_addr_nack();
        transaction t;
        bit [15:0] st;
        int e0;
        $display("[DIR] I2C address NACK");
        settle();
        e0 = errs();
        t = mk(2, 8'hA5, 16, 8, 8, 7'h42);
        env.drv.apply_cfg(t);
        vif.ea_own = 7'h43;                              // target answers a different address
        t.exp_nbytes = 1; t.exp_ack_a = 1; t.cmp_data = 0; t.err_case = 1;
        expect_txn(t);
        env.drv.uart_send(8'hA5);
        env.drv.wait_idle();
        env.drv.cfg_read(3'd7, st);
        chk(st === 16'h0042, "addr NACK: err_nack set, bridge idle");
        env.drv.cfg_write(3'd6, 16'd1);
        env.drv.cfg_read(3'd7, st);
        chk(st === 16'h0002, "addr NACK: err_nack cleared");
        vif.ea_own = 7'h42;
        send_normal(2, 8'h5A);
        env.drv.cfg_read(3'd7, st);
        chk(st === 16'h0002, "addr NACK: clean after recovery");
        settle();
        if (errs() == e0) env.cov.sample_err(ERR_ADDR_NACK);
    endtask

    // ---------------- I2C data NACK ----------------
    task sc_data_nack();
        transaction t;
        bit [15:0] st;
        int e0;
        $display("[DIR] I2C data NACK");
        settle();
        e0 = errs();
        t = mk(4, 8'h3C, 16, 8, 8, 7'h42);
        env.drv.apply_cfg(t);
        vif.ea_ready = 1'b0;                             // target will NACK the data byte
        t.exp_ack_d = 1; t.err_case = 1;
        expect_txn(t);
        env.drv.spi_send(8'h3C);
        env.drv.wait_idle();
        env.drv.cfg_read(3'd7, st);
        chk(st === 16'h0042, "data NACK: err_nack set, bridge idle");
        env.drv.cfg_write(3'd6, 16'd1);
        vif.ea_ready = 1'b1;
        send_normal(4, 8'hC3);
        env.drv.cfg_read(3'd7, st);
        chk(st === 16'h0002, "data NACK: clean after recovery");
        settle();
        if (errs() == e0) env.cov.sample_err(ERR_DATA_NACK);
    endtask

    // ---------------- UART framing error ----------------
    task sc_frame();
        transaction t;
        bit [15:0] st;
        int e0, o0;
        $display("[DIR] UART bad stop bit");
        settle();
        e0 = errs();
        t = mk(0, 8'h77, 16, 8, 8, 7'h42);
        env.drv.apply_cfg(t);
        o0 = env.scb.n_obs;
        uart_badstop(8'h77);
        env.drv.wait_idle();
        env.drv.cfg_read(3'd7, st);
        chk(st === 16'h0082, "frame error: err_frame set, FIFO empty, idle");
        settle();
        chk(env.scb.n_obs === o0, "frame error: corrupted frame not forwarded");
        env.drv.cfg_write(3'd6, 16'd1);
        send_normal(0, 8'h3C);
        env.drv.cfg_read(3'd7, st);
        chk(st === 16'h0002, "frame error: clean after recovery");
        settle();
        if (errs() == e0) env.cov.sample_err(ERR_FRAME);
    endtask

    // ---------------- rejected configuration writes ----------------
    task sc_cfg_reject();
        transaction t;
        bit [15:0] st, rd;
        int e0;
        $display("[DIR] rejected configuration writes");
        settle();
        e0 = errs();
        t = mk(0, 8'h00, 16, 8, 8, 7'h42);
        env.drv.apply_cfg(t);
        env.drv.cfg_write(3'd1, 16'd3);                  // divider < 4
        env.drv.cfg_write(3'd3, 16'd0);                  // divider < 4
        env.drv.cfg_write(3'd7, 16'hFFFF);               // read-only STATUS
        env.drv.cfg_read(3'd7, st);
        chk(st === 16'h0012, "cfg reject: err_cfg set");
        env.drv.cfg_read(3'd1, rd); chk(rd === 16'd16, "cfg reject: BAUD_DIV unchanged");
        env.drv.cfg_read(3'd3, rd); chk(rd === 16'd8,  "cfg reject: SPI_CLK_DIV unchanged");
        env.drv.cfg_write(3'd6, 16'd1);
        env.drv.cfg_read(3'd7, st);
        chk(st === 16'h0002, "cfg reject: err_cfg cleared");
        if (errs() == e0) env.cov.sample_err(ERR_CFG_REJ);
    endtask

    // Same as send_normal but returns right after the source frame so the caller can poke the bridge mid-transfer
    task send_normal_start(int mode, bit [7:0] d);
        transaction t;
        t = mk(mode, d, env.cfg.baud, env.cfg.sdiv, env.cfg.idiv, env.cfg.addr);
        expect_txn(t);
        env.drv.uart_send(d);
    endtask

    // ---------------- config lock while a transfer is in flight ----------------
    task sc_lock();
        transaction t;
        bit [15:0] st, rd;
        int e0;
        $display("[DIR] config lock during a transfer");
        settle();
        e0 = errs();
        t = mk(0, 8'h5A, 16, 200, 8, 7'h42);             // slow SPI sink keeps the bridge busy
        env.drv.apply_cfg(t);
        send_normal_start(0, 8'h5A);
        repeat (20) @(posedge vif.clk);
        env.drv.cfg_read(3'd7, st);
        chk(st[0] === 1'b1, "lock: bridge busy");
        env.drv.cfg_write(3'd0, 16'd1);                  // MODE write must be rejected
        env.drv.cfg_read(3'd0, rd);
        chk(rd === 16'd0, "lock: MODE unchanged");
        env.drv.cfg_write(3'd2, 16'd1);                  // SPI_CFG write must be rejected
        env.drv.cfg_read(3'd2, rd);
        chk(rd === 16'd0, "lock: SPI_CFG unchanged");
        env.drv.wait_idle();
        env.drv.cfg_read(3'd7, st);
        chk(st === 16'h0012, "lock: err_cfg set, bridge idle again");
        env.drv.cfg_write(3'd6, 16'd1);
        settle();
        if (errs() == e0) env.cov.sample_err(ERR_CFG_REJ);
    endtask

    // ---------------- FIFO overflow (UART source cannot push back) ----------------
    task sc_overflow();
        transaction t;
        bit [15:0] st;
        bit [7:0]  v;
        int e0;
        $display("[DIR] FIFO overflow: 12 fast UART bytes, very slow SPI sink");
        settle();
        e0 = errs();
        t = mk(0, 8'hB0, 16, 200, 8, 7'h42);
        env.drv.apply_cfg(t);
        for (int i = 0; i < 9; i++) begin               // 1 in the sink + 8 in the FIFO survive
            v = 8'hB0 + i;
            expect_txn(mk(0, v, 16, 200, 8, 7'h42));
        end
        for (int i = 0; i < 12; i++) begin
            v = 8'hB0 + i;
            env.drv.uart_send(v);
        end
        env.drv.wait_idle();
        env.drv.cfg_read(3'd7, st);
        chk(st === 16'h0022, "overflow: err_ovf set, bridge idle");
        settle();
        env.drv.cfg_write(3'd6, 16'd1);
        if (errs() == e0) env.cov.sample_err(ERR_OVERFLOW);
    endtask

    // ---------------- FIFO full -> real I2C data NACK ----------------
    task sc_full_nack();
        transaction t;
        bit [15:0] st;
        bit [9:0]  nd;
        bit        na, a, d;
        bit [7:0]  v;
        int e0;
        $display("[DIR] FIFO full -> I2C data NACK (mode 011, slow UART sink)");
        settle();
        e0 = errs();
        t = mk(3, 8'h30, 1000, 8, 8, 7'h42);
        env.drv.apply_cfg(t);
        for (int i = 0; i < 9; i++) begin
            v = 8'h30 + i;
            expect_txn(mk(3, v, 1000, 8, 8, 7'h42));
        end
        nd = 10'd0; na = 1'b0;
        for (int i = 0; i < 10; i++) begin
            v = 8'h30 + i;
            env.drv.i2c_write(7'h42, v, a, d);
            nd[i] = d;
            na = na | a;
        end
        chk(nd === 10'h200, "full-FIFO: bytes 0-8 ACKed, byte 9 NACKed");
        chk(na === 1'b0,    "full-FIFO: address always ACKed");
        env.drv.wait_idle();
        env.drv.cfg_read(3'd7, st);
        chk(st === 16'h0002, "full-FIFO: no overflow flag (backpressure by NACK)");
        settle();
        if (errs() == e0) env.cov.sample_err(ERR_FULL_NACK);
    endtask

    // ---------------- reset in the middle of a transfer ----------------
    task sc_reset();
        transaction t;
        bit [15:0] st, rd;
        int e0, o0;
        bit outs_idle;
        $display("[DIR] reset in the middle of a transfer");
        settle();
        e0 = errs();
        t = mk(0, 8'hC1, 16, 200, 8, 7'h42);
        env.drv.apply_cfg(t);
        env.drv.uart_send(8'hC1);                        // no expectation: the reset aborts it
        repeat (200) @(posedge vif.clk); #1;
        chk(vif.b_cs_n === 1'b0, "reset: SPI transfer in flight");
        env.drv.cfg_read(3'd7, st);
        chk(st[0] === 1'b1, "reset: STATUS.busy before reset");
        o0 = env.scb.n_obs;
        $display("[DIR] reset asserted at %0d ns", $time);
        vif.rst_n = 0;
        repeat (4) @(posedge vif.clk); #1;
        outs_idle = (vif.uart_txd === 1'b1) && (vif.b_cs_n === 1'b1) && (vif.scl_a_s === 1'b1) && (vif.sda_a_s === 1'b1);
        chk(outs_idle, "reset: all outputs idle");
        vif.rst_n = 1;
        repeat (4) @(posedge vif.clk); #1;
        env.drv.cfg_read(3'd7, st); chk(st === 16'h0002, "reset: STATUS back to reset value");
        env.drv.cfg_read(3'd0, rd); chk(rd === 16'd0,    "reset: MODE back to default");
        env.drv.cfg_read(3'd1, rd); chk(rd === 16'd16,   "reset: BAUD_DIV back to default");
        env.drv.cfg_read(3'd3, rd); chk(rd === 16'd8,    "reset: SPI_CLK_DIV back to default");
        env.cfg.mode = 0; env.cfg.baud = 16; env.cfg.sdiv = 8; env.cfg.idiv = 8;
        env.cfg.cpol = 0; env.cfg.cpha = 0; env.cfg.addr = 7'h42;
        vif.ea_own = 7'h42; vif.ea_ready = 1'b1;
        settle();
        chk(env.scb.n_obs === o0, "reset: aborted transfer produced no observation");
        send_normal(0, 8'hA5);
        env.drv.cfg_read(3'd7, st);
        chk(st === 16'h0002, "reset: normal transfer works afterwards");
        settle();
        if (errs() == e0) env.cov.sample_err(ERR_RESET);
    endtask

    task run_all();
        $display("---------------- DIRECTED ERROR / BOUNDARY TESTS ----------------");
        sc_invalid(6, ERR_MODE6);
        sc_invalid(7, ERR_MODE7);
        sc_addr_nack();
        sc_data_nack();
        sc_frame();
        sc_cfg_reject();
        sc_lock();
        sc_overflow();
        sc_full_nack();
        sc_reset();
        repeat (500) @(posedge vif.clk);
        $display("[DIR] %0d extra expected transactions, %0d directed checks", n_extra, n_checks);
    endtask
endclass