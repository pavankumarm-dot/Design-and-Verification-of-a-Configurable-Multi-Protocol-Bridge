    task automatic stage7_activity;
        int workload, first_route, last_route, count;
        if (!$value$plusargs("WORKLOAD=%d", workload) || workload < 0 || workload > 9)
            $fatal(1, "Invalid activity workload");
        #1000;
        $display("ACTIVITY_START,%0d,%0d", workload, $time);
        if (workload == 0) begin
            #100000;
        end else begin
            first_route = workload <= 6 ? workload-1 : 0;
            last_route = workload == 7 ? 5 : first_route;
            count = workload == 7 || workload == 8 ? 8 : 32;
            for (int route=first_route; route<=last_route; route++) begin
                if (workload == 9) setup(route,4,4,4,3,'h55);
                else setup(route,route==2?80:16,8,8,route%4,address_at(route%5));
                for (int n=0; n<count; n++)
                    send(byte'(next_random()),1,0,workload==9?350:1,route==1?90:route==4?360:75);
                drain();
            end
        end
        $display("ACTIVITY_END,%0d,%0d,%0d,%0d",workload,$time,accepted,delivered);
    endtask
