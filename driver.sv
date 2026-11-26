class driver;
    virtual bridge_if       vif;
    mailbox #(transaction)  gen2drv;
    mailbox #(transaction)  drv2scb;
    cfg_mirror              cfg;
    int                     errors = 0;
    int                     sent   = 0;
    localparam int SPI_HALF_NS = 60;      // external SPI master half period

    function new(virtual bridge_if vif,
                 mailbox #(transaction) gen2drv,
                 mailbox #(transaction) drv2scb,
                 cfg_mirror cfg);
        this.vif = vif; this.gen2drv = gen2drv; this.drv2scb = drv2scb; this.cfg = cfg;
    endfunction

    // ---------------- configuration port ----------------
    task cfg_write(input bit [2:0] a, input bit [15:0] d);
        @(vif.cb);
        vif.cb.cfg_addr  <= a;
        vif.cb.cfg_wdata <= d;
        vif.cb.cfg_we    <= 1'b1;
        @(vif.cb);
        vif.cb.cfg_we    <= 1'b0;
    endtask

    task cfg_read(input bit [2:0] a, output bit [15:0] d);
        @(vif.cb);
        vif.cb.cfg_we   <= 1'b0;
        vif.cb.cfg_addr <= a;
        @(vif.cb);
        @(vif.cb);
        d = vif.cb.cfg_rdata;
    endtask

    // STATUS: bit0 busy, bit1 fifo_empty -> idle when {bit1,bit0} = 2'b10
    task wait_idle();
        bit [15:0] s;
        int k = 0;
        repeat (6) @(vif.cb);
        cfg_read(3'd7, s);
        while (!(s[0] === 1'b0 && s[1] === 1'b1) && k < 100000) begin
            repeat (10) @(vif.cb);
            cfg_read(3'd7, s);
            k++;
        end
        if (k >= 100000) begin
            errors++; $display("DRV ERROR: bridge never returned to idle");
        end
        repeat (4) @(vif.cb);
    endtask

    task apply_cfg(transaction t);
        bit [15:0] rd;
        wait_idle();
        cfg_write(3'd1, t.baud);
        cfg_write(3'd2, {14'd0, t.cpha, t.cpol});
        cfg_write(3'd3, t.sdiv);
        cfg_write(3'd4, {9'd0, t.addr});
        cfg_write(3'd5, t.idiv);
        cfg_write(3'd0, {13'd0, t.mode});
        cfg_write(3'd6, 16'd1);                       // clear sticky errors
        cfg_read(3'd0, rd); if (rd !== {13'd0, t.mode})      begin errors++; $display("DRV ERROR: MODE readback %h",  rd); end
        cfg_read(3'd1, rd); if (rd !== t.baud)               begin errors++; $display("DRV ERROR: BAUD readback %h",  rd); end
        cfg_read(3'd2, rd); if (rd !== {14'd0, t.cpha, t.cpol}) begin errors++; $display("DRV ERROR: SPI_CFG readback %h", rd); end
        cfg_read(3'd3, rd); if (rd !== t.sdiv)               begin errors++; $display("DRV ERROR: SDIV readback %h",  rd); end
        cfg_read(3'd4, rd); if (rd !== {9'd0, t.addr})       begin errors++; $display("DRV ERROR: I2C_ADDR readback %h", rd); end
        cfg_read(3'd5, rd); if (rd !== t.idiv)               begin errors++; $display("DRV ERROR: IDIV readback %h",  rd); end
        cfg.mode = t.mode; cfg.baud = t.baud; cfg.cpol = t.cpol; cfg.cpha = t.cpha;
        cfg.sdiv = t.sdiv; cfg.idiv = t.idiv; cfg.addr = t.addr;
        vif.ea_own   = t.addr;                        // external target answers the same address
        vif.ea_ready = 1'b1;
    endtask

    // ---------------- UART source: 8N1, LSB first ----------------
    task uart_send(bit [7:0] d);
        int bit_ns = cfg.baud * `CLK_NS;
        @(negedge vif.clk);
        vif.uart_rxd = 1'b0; #(bit_ns);
        for (int i = 0; i < 8; i++) begin vif.uart_rxd = d[i]; #(bit_ns); end
        vif.uart_rxd = 1'b1; #(bit_ns);
    endtask

    // ---------------- SPI source: external master, MSB first ----------------
    task spi_send(bit [7:0] d);
        int h = SPI_HALF_NS;
        vif.x_sclk = cfg.cpol; vif.x_cs_n = 1'b1; #(h);
        vif.x_cs_n = 1'b0;
        if (!cfg.cpha) vif.x_mosi = d[7];            // CPHA=0: data valid before first edge
        #(2*h);
        for (int i = 7; i >= 0; i--) begin
            vif.x_sclk = ~cfg.cpol;                  // leading edge
            if (cfg.cpha) vif.x_mosi = d[i];         // CPHA=1: data changes on leading edge
            #(h);
            vif.x_sclk = cfg.cpol;                   // trailing edge
            if (!cfg.cpha && i > 0) vif.x_mosi = d[i-1];
            #(h);
        end
        #(2*h);
        vif.x_cs_n = 1'b1; #(2*h);
    endtask

    // ---------------- I2C source: external master on bus B ----------------
    task i2c_byte(input bit [7:0] b, input int q, output bit nack);
        for (int i = 7; i >= 0; i--) begin
            vif.xm_sda_o = b[i]; #(q);
            vif.xm_scl_o = 1'b1; #(2*q);
            vif.xm_scl_o = 1'b0; #(q);
        end
        vif.xm_sda_o = 1'b1; #(q);                   // release SDA for the ACK slot
        vif.xm_scl_o = 1'b1; #(q);
        nack = (vif.sda_b_s !== 1'b0);               // X counts as NACK
        #(q);
        vif.xm_scl_o = 1'b0; #(q);
    endtask

    task i2c_write(bit [6:0] a, bit [7:0] d, output bit nack_a, output bit nack_d);
        int q = cfg.idiv * `CLK_NS;                  // one quarter of an SCL period
        nack_a = 0; nack_d = 0;
        vif.xm_sda_o = 1'b1; vif.xm_scl_o = 1'b1; #(2*q);
        vif.xm_sda_o = 1'b0; #(q);                   // START
        vif.xm_scl_o = 1'b0; #(q);
        i2c_byte({a, 1'b0}, q, nack_a);
        if (!nack_a) i2c_byte(d, q, nack_d);
        vif.xm_sda_o = 1'b0; #(q);                   // STOP
        vif.xm_scl_o = 1'b1; #(q);
        vif.xm_sda_o = 1'b1; #(2*q);
    endtask

    // ---------------- main loop ----------------
    task run();
        transaction t;
        bit na, nd;
        bit [15:0] st;
        forever begin
            gen2drv.get(t);
            apply_cfg(t);
            drv2scb.put(t);                          // expectation goes first
            case (t.mode)
                3'd0, 3'd2: uart_send(t.data);
                3'd1, 3'd4: spi_send(t.data);
                3'd3, 3'd5: begin
                    i2c_write(t.addr, t.data, na, nd);
                    if (na || nd) begin
                        errors++;
                        $display("DRV ERROR: #%0d bridge NACKed (addr=%0b data=%0b)", t.id, na, nd);
                    end
                end
                default: ;
            endcase
            wait_idle();
            cfg_read(3'd7, st);
            if (st !== 16'h0002) begin
                errors++;
                $display("DRV ERROR: #%0d STATUS=%04h, expected 0002", t.id, st);
            end
            sent++;
            repeat (10) @(vif.cb);
        end
    endtask
endclass