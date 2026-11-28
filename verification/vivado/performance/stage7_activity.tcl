run 1 us
open_saif activity.saif
log_saif [get_objects -r /tb_bridge_integrated/dut/*]
run all
close_saif
quit
