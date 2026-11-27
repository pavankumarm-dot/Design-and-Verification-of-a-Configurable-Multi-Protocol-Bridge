    // Schedule writes from a protocol start and from the public busy output.
    task automatic pin_lock;
        setup(0,32,100);
        fork
            send(8'ha5);
            begin
                @(negedge uart_rxd);
                repeat(8) @(negedge clk);
                write_cfg(1,64,1);
                status_check('h10,'h10);
            end
        join
        wait(busy);
        write_cfg(0,5,1);
        drain();
        write_cfg(6,1);
        status_check('h10,0);
        setup(5);
        send(8'h5a);drain();
    endtask

    task automatic pin_reset;
        setup(0,16,80);
        attempted++;ingress_aborted++;
        uart_rxd=0;#70;reset_bridge();
        send(8'ha1);drain();

        setup(0,4,400);
        for(int j=0;j<5;j++) send(byte'(j));
        #40;status_check('h0f07,'h0401);
        reset_bridge();drain();send(8'ha2);drain();

        setup(1,64);
        fork
            send(8'ha5);
            begin
                @(negedge uart_txd);
                #150;reset_bridge();
            end
        join
        drain();send(8'ha6);drain();
    endtask
