class base_test;
    environment      env;
    directed_errors  dir;
    int unsigned     seed = 1;
    int              problems = 0;
    int              total = 0;

    function new(virtual bridge_if vif);
        void'($value$plusargs("SEED=%d", seed));
        $display("Random seed = %0d", seed);
        env = new(vif, seed);
    endfunction

    task run();
        env.start();
        env.gen.directed_all_modes();      // 30
        env.gen.directed_spi_cfgs();       // 16
        env.gen.directed_i2c_cfgs();       // 16
        env.gen.directed_rates();          // 6
        env.gen.random(40);                // 40, constrained-random
        env.wait_done(env.gen.count);

        dir = new(env);
        dir.run_all();                     // error, boundary, reset and config scenarios

        total = env.gen.count + dir.n_extra;
        problems = env.report(total);
    endtask
endclass