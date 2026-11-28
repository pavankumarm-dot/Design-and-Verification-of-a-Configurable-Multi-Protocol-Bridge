    task automatic stage7_divider_bursts;
        for (int route=0; route<6; route++) begin
            for (int setting=0; setting<4; setting++) begin
                int uart_div, spi_div, i2c_div, deadline_cycles, sent;
                time started;
                uart_div = setting==3 ? 65535 : rate(setting,16,31);
                spi_div = setting==3 ? 65535 : rate(setting,8,13);
                i2c_div = setting==3 ? 65535 : rate(setting,8,19);
                setup(route,uart_div,spi_div,i2c_div,route%4,address_at(route%5));
                bounds(route,deadline_cycles);
                started=$time;
                sent=setting==3 ? 2 : 8;
                for (int n=0; n<sent; n++) begin
                    send(byte'(next_random()),1,0,2,route==1?90:route==4?360:75);
                    if (setting==3) drain(deadline_cycles);
                end
                if (setting!=3) drain(sent*deadline_cycles);
                $display("DIVIDER_BURST,%0d,%0d,%0d,%0d,%0d,%0d,%0d",
                         route,setting,uart_div,spi_div,i2c_div,sent,$time-started);
            end
        end
    endtask
