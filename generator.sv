class generator;
    mailbox #(transaction) gen2drv;
    int unsigned seed;
    int          count = 0;
    bit [7:0]    pat [5];
    transaction  rnd;            // one object whose RNG state persists across randomize() calls

    function new(mailbox #(transaction) gen2drv, int unsigned seed);
        this.gen2drv = gen2drv;
        this.seed    = seed;
        pat[0] = 8'h00; pat[1] = 8'hFF; pat[2] = 8'hAA; pat[3] = 8'h55; pat[4] = 8'hA5;
        rnd = new();
        rnd.srandom(seed);       // seeded once -> reproducible, not correlated
    endfunction

    task put_dir(input int mode, input bit [7:0] data, input int baud, input int sdiv,
                 input int idiv, input bit [6:0] addr, input bit cpol, input bit cpha);
        transaction t;
        t = new();
        t.mode = mode; t.data = data; t.baud = baud; t.sdiv = sdiv;
        t.idiv = idiv; t.addr = addr; t.cpol = cpol; t.cpha = cpha;
        t.set_sink();
        count++; t.id = count;
        gen2drv.put(t);
    endtask

    // 6 modes x {00, FF, AA, 55, A5}, default configuration (30)
    task directed_all_modes();
        for (int m = 0; m < 6; m++)
            for (int p = 0; p < 5; p++)
                put_dir(m, pat[p], 16, 8, 8, 7'h42, 0, 0);
    endtask

    // SPI modes x four CPOL/CPHA settings, data A5 (16)
    task directed_spi_cfgs();
        int spi_modes [4];
        spi_modes[0] = 0; spi_modes[1] = 1; spi_modes[2] = 4; spi_modes[3] = 5;
        for (int i = 0; i < 4; i++)
            for (int c = 0; c < 4; c++)
                put_dir(spi_modes[i], 8'hA5, 16, 8, 8, 7'h42, c[0], c[1]);
    endtask

    // I2C modes 2 and 3 x 4 target addresses x 2 SCL speeds (16)
    task directed_i2c_cfgs();
        bit [6:0] addrs [4];
        int       idivs [2];
        addrs[0] = 7'h01; addrs[1] = 7'h7F; addrs[2] = 7'h08; addrs[3] = 7'h42;
        idivs[0] = 8;     idivs[1] = 16;
        for (int m = 2; m <= 3; m++)
            for (int a = 0; a < 4; a++)
                for (int d = 0; d < 2; d++)
                    put_dir(m, 8'hC3, 16, 8, idivs[d], addrs[a], 0, 0);
    endtask

    // UART baud and SPI divider variants (6)
    task directed_rates();
        put_dir(0, 8'hA5,  8, 8, 8, 7'h42, 0, 0);
        put_dir(0, 8'h5A, 32, 8, 8, 7'h42, 0, 0);
        put_dir(1, 8'hA5,  8, 8, 8, 7'h42, 0, 0);
        put_dir(1, 8'h5A, 32, 8, 8, 7'h42, 0, 0);
        put_dir(0, 8'hC3, 16, 4, 8, 7'h42, 0, 0);
        put_dir(0, 8'h3C, 16, 16, 8, 7'h42, 0, 0);
    endtask

    // Constrained-random: mode, data, SPI config, dividers, I2C address
    task random(int n);
        transaction t;
        for (int i = 0; i < n; i++) begin
            if (!rnd.randomize()) $display("GEN ERROR: randomize() failed");
            t = new();
            t.mode = rnd.mode; t.data = rnd.data; t.cpol = rnd.cpol; t.cpha = rnd.cpha;
            t.baud = rnd.baud; t.sdiv = rnd.sdiv; t.idiv = rnd.idiv; t.addr = rnd.addr;
            t.set_sink();
            count++; t.id = count;
            gen2drv.put(t);
        end
    endtask
endclass