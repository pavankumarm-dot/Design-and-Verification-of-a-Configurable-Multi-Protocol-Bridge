class monitor;
    virtual bridge_if       vif;
    mailbox #(transaction)  mon2scb;
    cfg_mirror              cfg;

    // SPI decoder state
    int       spi_ei = 0;
    bit [7:0] spi_sh = 0;
    bit       spi_pol_ok = 1;
    // I2C decoder state
    int       i_cnt = 0, i_nb = 0;
    bit [7:0] i_sh = 0, i_b0 = 0, i_b1 = 0;
    bit       i_a0 = 1, i_a1 = 1, i_per_ok = 1, i_started = 0;
    time      i_last = 0;

    function new(virtual bridge_if vif, mailbox #(transaction) mon2scb, cfg_mirror cfg);
        this.vif = vif; this.mon2scb = mon2scb; this.cfg = cfg;
    endfunction

    task run();
        fork
            mon_uart();
            mon_spi();
            mon_i2c();
        join_none
    endtask

    // ---------- UART TX frames (sink of modes 001, 011) ----------
    task mon_uart();
        int bit_ns; bit [7:0] s; bit ok; transaction t;
        forever begin
            @(negedge vif.uart_txd);
            if (vif.rst_n) begin
                bit_ns = cfg.baud * `CLK_NS;
                ok = 1; s = 0;
                #(bit_ns/2);
                if (vif.uart_txd !== 1'b0) ok = 0;
                else begin
                    for (int i = 0; i < 8; i++) begin #(bit_ns); s = {vif.uart_txd, s[7:1]}; end
                    #(bit_ns);
                    if (vif.uart_txd !== 1'b1) ok = 0;
                end
                t = new(); t.sink = SINK_UART; t.data = s; t.ok_frame = ok;
                mon2scb.put(t);
            end
        end
    endtask

    // ---------- SPI master (sink of modes 000, 101) ----------
    task mon_spi();
        fork
            forever begin
                @(negedge vif.b_cs_n);
                spi_ei = 0; spi_sh = 0; spi_pol_ok = 1;
            end
            forever begin
                @(vif.b_sclk);
                if (vif.b_cs_n === 1'b0) begin
                    if (spi_ei == 0 && vif.b_sclk !== !cfg.cpol) spi_pol_ok = 0;
                    if ((spi_ei % 2) == (cfg.cpha ? 1 : 0)) spi_sh = {spi_sh[6:0], vif.b_mosi};
                    spi_ei++;
                end
            end
            forever begin
                transaction t;
                @(posedge vif.b_cs_n);
                if (vif.rst_n) begin
                    t = new(); t.sink = SINK_SPI; t.data = spi_sh;
                    t.edges = spi_ei; t.ok_frame = spi_pol_ok;
                    mon2scb.put(t);
                end
            end
        join_none
    endtask

    // ---------- I2C bus A (sink of modes 010, 100) ----------
    task mon_i2c();
        fork
            forever begin                                    // START
                @(negedge vif.sda_a_s);
                if (vif.scl_a_s === 1'b1 && vif.rst_n) begin
                    i_started = 1; i_cnt = 0; i_nb = 0;
                    i_b0 = 0; i_b1 = 0; i_a0 = 1; i_a1 = 1; i_per_ok = 1;
                end
            end
            forever begin                                    // bits, ACK slots
                @(posedge vif.scl_a_s);
                if (i_started) begin
                    if (i_cnt < 8) begin
                        i_sh = {i_sh[6:0], vif.sda_a_s};
                        i_cnt++;
                        if (i_cnt >= 2 && ($time - i_last) != 4 * cfg.idiv * `CLK_NS) i_per_ok = 0;
                        if (i_cnt == 8) begin
                            if (i_nb == 0) i_b0 = i_sh;
                            else if (i_nb == 1) i_b1 = i_sh;
                        end
                    end else begin
                        if (i_nb == 0) i_a0 = vif.sda_a_s;
                        else if (i_nb == 1) i_a1 = vif.sda_a_s;
                        i_cnt = 0; i_nb++;
                    end
                    i_last = $time;
                end
            end
            forever begin                                    // STOP
                transaction t;
                @(posedge vif.sda_a_s);
                if (vif.scl_a_s === 1'b1 && vif.rst_n && i_started) begin
                    t = new(); t.sink = SINK_I2C;
                    t.addr_byte = i_b0; t.data = i_b1;
                    t.ack_a = i_a0; t.ack_d = i_a1;
                    t.nbytes = i_nb; t.ok_frame = i_per_ok;
                    i_started = 0;
                    mon2scb.put(t);
                end
            end
        join_none
    endtask
endclass