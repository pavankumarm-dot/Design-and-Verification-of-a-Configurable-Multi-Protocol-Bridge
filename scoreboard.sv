class scoreboard;
    mailbox #(transaction) drv2scb;
    mailbox #(transaction) mon2scb;
    functional_cov         cov;
    transaction            exp_q [$];
    int errors = 0, checked = 0, n_exp = 0, n_obs = 0, unexpected = 0;

    function new(mailbox #(transaction) drv2scb, mailbox #(transaction) mon2scb,
                 functional_cov cov);
        this.drv2scb = drv2scb; this.mon2scb = mon2scb; this.cov = cov;
    endfunction

    task run();
        fork
            get_expected();
            compare_loop();
        join_none
    endtask

    task get_expected();
        transaction e;
        forever begin
            drv2scb.get(e);
            exp_q.push_back(e);
            n_exp++;
        end
    endtask

    task compare_loop();
        transaction o, e;
        forever begin
            mon2scb.get(o);
            n_obs++;
            if (exp_q.size() == 0) begin
                unexpected++; errors++;
                $display("[SCB] ERROR: unexpected/duplicate %s transaction, data=%02h",
                         o.sink.name(), o.data);
            end else begin
                e = exp_q.pop_front();
                check(e, o);
            end
        end
    endtask

    function void check(transaction e, transaction o);
        bit ok = 1;
        string why = "";
        if (o.sink !== e.sink)                begin ok = 0; why = {why, " [wrong sink]"}; end
        if (e.cmp_data && o.data !== e.data)  begin ok = 0; why = {why, " [data mismatch]"}; end
        case (e.sink)
            SINK_UART: if (!o.ok_frame) begin ok = 0; why = {why, " [UART framing]"}; end
            SINK_SPI: begin
                if (o.edges != 16)  begin ok = 0; why = {why, " [SCLK edge count]"}; end
                if (!o.ok_frame)    begin ok = 0; why = {why, " [SCLK idle polarity]"}; end
            end
            SINK_I2C: begin
                if (o.nbytes != e.exp_nbytes)        begin ok = 0; why = {why, " [I2C byte count]"}; end
                if (o.addr_byte !== {e.addr, 1'b0})  begin ok = 0; why = {why, " [I2C address byte]"}; end
                if (o.ack_a !== e.exp_ack_a)         begin ok = 0; why = {why, " [I2C address ACK]"}; end
                if (e.exp_nbytes == 2 && o.ack_d !== e.exp_ack_d)
                                                     begin ok = 0; why = {why, " [I2C data ACK]"}; end
                if (!o.ok_frame)                     begin ok = 0; why = {why, " [SCL period]"}; end
            end
        endcase
        checked++;
        if (!ok) errors++;
        else if (!e.err_case) cov.sample_txn(e);   // only passing, normal transfers count as traffic coverage
        $display("[SCB] #%0d mode=%0d %-9s exp=%02h obs=%02h : %s%s%s",
                 e.id, e.mode, e.conv(), e.data, o.data, ok ? "PASS" : "FAIL", why,
                 e.err_case ? "  (expected-error case)" : "");
    endfunction

    function int missing();
        return exp_q.size();
    endfunction
endclass