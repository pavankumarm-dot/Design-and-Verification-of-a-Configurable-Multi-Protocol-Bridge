    task automatic stage8_demo;
        for (int route=0; route<6; route++) begin
            setup(route,16,8,8,route%4,address_at(route%5));
            $display("DEMO_CONFIG,%0d,%0d,%02h",route,format,address);
            send(8'ha5);drain();
            send(8'h5a);drain();
            send(8'h00);drain();
            send(8'hff);drain();
        end
        setup(0,4,400);
        send(8'ha5);send(8'h5a);send(8'h00); #40;
        status_check('h0f03,'h0201);
        write_cfg(0,1,1);
        status_check('h10,'h10);
        drain();
        write_cfg(6,1);
        status_check('h10,0);
        uart_frame(8'h55,0);
        #100;
        status_check('h0080,'h0080);
        reset_bridge();
        status_check('h00ff,'h0002);
        setup(0);
        send(8'hff);drain();
        $display("DEMO_COMPLETE,%0d",delivered);
    endtask
