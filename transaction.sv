typedef enum int {SINK_UART = 0, SINK_SPI = 1, SINK_I2C = 2} sink_e;

// Shared, driver-owned copy of the active bridge configuration.
class cfg_mirror;
    bit [2:0]  mode = 3'd0;
    bit [15:0] baud = 16'd16;
    bit [15:0] sdiv = 16'd8;
    bit [15:0] idiv = 16'd8;
    bit        cpol = 1'b0;
    bit        cpha = 1'b0;
    bit [6:0]  addr = 7'h42;
endclass

class transaction;
    // ---- stimulus / expectation fields ----
    rand bit [2:0]  mode;
    rand bit [7:0]  data;
    rand bit        cpol, cpha;
    rand bit [15:0] baud, sdiv, idiv;
    rand bit [6:0]  addr;

    // ---- filled in by set_sink() or by the monitor ----
    sink_e     sink;
    bit [7:0]  addr_byte;     // I2C: address+W byte seen on the wire
    bit        ack_a, ack_d;  // I2C ACK bits seen on the wire (0 = ACK)
    int        nbytes;        // I2C: bytes on the wire
    int        edges;         // SPI: SCLK edges seen while CS_N low
    bit        ok_frame;      // UART framing / SPI first-edge polarity / I2C SCL period
    int        id;

    // ---- expectation controls (Phase 9); defaults describe a normal, successful transfer ----
    int  exp_nbytes = 2;   // I2C: bytes expected on the wire
    bit  exp_ack_a  = 0;   // expected address ACK bit (0 = ACK, 1 = NACK)
    bit  exp_ack_d  = 0;   // expected data ACK bit (checked only when exp_nbytes == 2)
    bit  cmp_data   = 1;   // 0: do not compare the data byte
    bit  err_case   = 0;   // 1: expected-failure case, excluded from traffic coverage

    constraint c_mode { mode inside {[0:5]}; }
    constraint c_data {
        data dist { 8'h00 := 2, 8'hFF := 2, 8'hAA := 2, 8'h55 := 2, 8'hA5 := 2,
                    [8'h01:8'hFE] :/ 10 };
    }
    constraint c_cfg {
        baud inside {16'd8, 16'd16, 16'd32};
        sdiv inside {16'd4, 16'd8, 16'd16};
        idiv inside {16'd8, 16'd16};
        addr dist { 7'h01 := 1, 7'h42 := 2, 7'h7F := 1, [7'h08:7'h77] :/ 4 };
    }

    function new();
        mode = 0; data = 0; cpol = 0; cpha = 0;
        baud = 16; sdiv = 8; idiv = 8; addr = 7'h42;
        ok_frame = 1; id = 0;
    endfunction

    // Which protocol is the SINK for this mode
    function void set_sink();
        case (mode)
            3'd0, 3'd5: sink = SINK_SPI;
            3'd1, 3'd3: sink = SINK_UART;
            default:    sink = SINK_I2C;     // modes 2 and 4
        endcase
    endfunction

    function string conv();
        case (mode)
            3'd0: return "UART->SPI";
            3'd1: return "SPI->UART";
            3'd2: return "UART->I2C";
            3'd3: return "I2C->UART";
            3'd4: return "SPI->I2C";
            3'd5: return "I2C->SPI";
            default: return "INVALID";
        endcase
    endfunction

    function void display(string tag);
        $display("%s #%0d mode=%0d (%s) data=%02h cpol=%0b cpha=%0b baud=%0d sdiv=%0d addr=%02h idiv=%0d",
                 tag, id, mode, conv(), data, cpol, cpha, baud, sdiv, addr, idiv);
    endfunction
endclass

//=====================================================================
// Functional coverage model (kept in this file so no separate include is needed)
//=====================================================================
typedef enum int {ERR_MODE6, ERR_MODE7, ERR_ADDR_NACK, ERR_DATA_NACK, ERR_FRAME,
                  ERR_OVERFLOW, ERR_FULL_NACK, ERR_RESET, ERR_CFG_REJ} err_e;

class functional_cov;
    bit [2:0]  mode;
    bit [7:0]  data;
    bit [1:0]  spi_cfg;
    bit [15:0] baud, sdiv, idiv;
    bit [6:0]  addr;
    err_e      err_kind;

    covergroup cg_mode_data;
        cp_mode: coverpoint mode {
            bins m0 = {0}; bins m1 = {1}; bins m2 = {2};
            bins m3 = {3}; bins m4 = {4}; bins m5 = {5};
        }
        cp_data: coverpoint data {
            bins zero = {8'h00}; bins ones = {8'hFF}; bins aa = {8'hAA};
            bins h55  = {8'h55}; bins a5   = {8'hA5};
            bins low  = {[8'h01:8'h7F]};
            bins high = {[8'h80:8'hFE]};
        }
        x_mode_data: cross cp_mode, cp_data;
    endgroup

    covergroup cg_spi;
        cp_spi_mode: coverpoint mode { bins m0 = {0}; bins m1 = {1}; bins m4 = {4}; bins m5 = {5}; }
        cp_spi_cfg:  coverpoint spi_cfg { bins c00 = {2'b00}; bins c01 = {2'b01};
                                          bins c10 = {2'b10}; bins c11 = {2'b11}; }
        x_spi: cross cp_spi_mode, cp_spi_cfg;
    endgroup

    covergroup cg_i2c;
        cp_addr: coverpoint addr {
            bins lo = {7'h01}; bins typ = {7'h42}; bins hi = {7'h7F};
            bins other = {[7'h08:7'h41], [7'h43:7'h77]};
        }
        cp_idiv: coverpoint idiv { bins fast = {8}; bins slow = {16}; }
        x_i2c: cross cp_addr, cp_idiv;
    endgroup

    covergroup cg_baud;
        cp_baud: coverpoint baud { bins b8 = {8}; bins b16 = {16}; bins b32 = {32}; }
    endgroup

    covergroup cg_sdiv;
        cp_sdiv: coverpoint sdiv { bins d4 = {4}; bins d8 = {8}; bins d16 = {16}; }
    endgroup

    covergroup cg_error;
        cp_err: coverpoint err_kind;       // one bin per enum value: 9 bins
    endgroup

    function new();
        cg_mode_data = new(); cg_spi = new(); cg_i2c = new();
        cg_baud = new(); cg_sdiv = new(); cg_error = new();
    endfunction

    function void sample_txn(transaction t);
        mode = t.mode; data = t.data; spi_cfg = {t.cpol, t.cpha};
        baud = t.baud; sdiv = t.sdiv; idiv = t.idiv; addr = t.addr;
        cg_mode_data.sample();
        if (mode inside {0, 1, 4, 5}) cg_spi.sample();
        if (mode inside {2, 3, 4, 5}) cg_i2c.sample();
        if (mode <= 3)                cg_baud.sample();
        if (mode inside {0, 5})       cg_sdiv.sample();
    endfunction

    function void sample_err(err_e k);   // called by the Phase 9 directed tests
        err_kind = k;
        cg_error.sample();
    endfunction

    function void report();
        real a, b, c, d, e, g, tr, all;
        a = cg_mode_data.get_inst_coverage();
        b = cg_spi.get_inst_coverage();
        c = cg_i2c.get_inst_coverage();
        d = cg_baud.get_inst_coverage();
        e = cg_sdiv.get_inst_coverage();
        g = cg_error.get_inst_coverage();
        tr  = (a*55 + b*24 + c*14 + d*3 + e*3) / 99.0;
        all = (tr*99 + g*9) / 108.0;
        $display("---------------- FUNCTIONAL COVERAGE ----------------");
        $display("cg_mode_data : %6.2f %%   (55 bins: 6 mode, 7 data, 42 cross)", a);
        $display("cg_spi       : %6.2f %%   (24 bins: 4 mode, 4 cfg, 16 cross)", b);
        $display("cg_i2c       : %6.2f %%   (14 bins: 4 addr, 2 speed, 8 cross)", c);
        $display("cg_baud      : %6.2f %%   (3 bins)", d);
        $display("cg_sdiv      : %6.2f %%   (3 bins)", e);
        $display("cg_error     : %6.2f %%   (9 bins, error scenarios)", g);
        $display("traffic tier (99 bins)  : %6.2f %%   goal >= 80 : %s", tr, (tr >= 80.0) ? "MET" : "NOT MET");
        $display("all groups  (108 bins)  : %6.2f %%", all);
    endfunction
endclass