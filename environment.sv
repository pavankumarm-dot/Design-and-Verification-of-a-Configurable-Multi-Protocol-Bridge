class environment;
    virtual bridge_if       vif;
    generator               gen;
    driver                  drv;
    monitor                 mon;
    scoreboard              scb;
    functional_cov          cov;
    mailbox #(transaction)  gen2drv, drv2scb, mon2scb;
    cfg_mirror              cfg;

    function new(virtual bridge_if vif, int unsigned seed);
        this.vif = vif;
        gen2drv = new(); drv2scb = new(); mon2scb = new();
        cfg = new();
        cov = new();
        gen = new(gen2drv, seed);
        drv = new(vif, gen2drv, drv2scb, cfg);
        mon = new(vif, mon2scb, cfg);
        scb = new(drv2scb, mon2scb, cov);
    endfunction

    task start();
        fork
            drv.run();
            mon.run();
            scb.run();
        join_none
    endtask

    task wait_done(int n);
        int k = 0;
        while ((drv.sent < n || scb.checked < n) && k < 2000000) begin
            repeat (10) @(posedge vif.clk);
            k++;
        end
        repeat (500) @(posedge vif.clk);
    endtask

    function int report(int n);
        int miss = scb.missing();
        int tot  = drv.errors + scb.errors + miss;
        $display("==================== SUMMARY ====================");
        $display("generated=%0d driven=%0d expected=%0d observed=%0d checked=%0d",
                 n, drv.sent, scb.n_exp, scb.n_obs, scb.checked);
        $display("missing=%0d unexpected/duplicate=%0d scoreboard_errors=%0d driver_errors=%0d",
                 miss, scb.unexpected, scb.errors, drv.errors);
        if (scb.n_exp != n || scb.n_obs != n) tot++;
        $display("transaction problems = %0d", tot);
        cov.report();
        return tot;
    endfunction
endclass