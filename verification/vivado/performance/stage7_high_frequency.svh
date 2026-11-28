    task automatic stage7_high_frequency;
        int baud_cfg, spi_cfg, i2c_cfg;
        for (int adjusted=0; adjusted<2; adjusted++) begin
            for (int route=0; route<6; route++) begin
                for (int profile=0; profile<2; profile++) begin
                    time window_start;
                    int delivered_before, count;
                    baud_cfg = profile ? (route==2?80:16) : 4;
                    spi_cfg = profile ? 8 : 4;
                    i2c_cfg = profile ? 8 : 4;
                    if (adjusted) begin
                        baud_cfg = (10000*baud_cfg+CYCLE_PS/2)/CYCLE_PS;
                        spi_cfg = (10000*spi_cfg+CYCLE_PS/2)/CYCLE_PS;
                        i2c_cfg = (10000*i2c_cfg+CYCLE_PS/2)/CYCLE_PS;
                    end
                    setup(route,baud_cfg,spi_cfg,i2c_cfg,route%4,address_at(route%5));
                    window_start=$time;
                    delivered_before=delivered;
                    count=profile ? 8 : 1;
                    for (int n=0; n<count; n++)
                        send(byte'(next_random()),1,0,2,route==1?90:route==4?360:75);
                    drain();
                    check(delivered-delivered_before==count,"lossless profile");
                    $display("HIGH_WINDOW,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d",
                             adjusted,route,profile,baud_cfg,spi_cfg,i2c_cfg,count,$time-window_start);
                end
            end
        end
        // Reset and repeat one decoded transfer on every route.
        reset_bridge();
        exhaust(1);
        $display("HIGH_COMPLETE,%0d,%0d",CYCLE_PS,delivered);
    endtask
