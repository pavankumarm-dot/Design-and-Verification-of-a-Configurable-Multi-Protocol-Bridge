lassign $argv checkpoint activity
open_checkpoint $checkpoint
read_saif -strip_path tb_bridge_integrated/dut $activity
report_power -file activity_power.rpt
puts STAGE7_ACTIVITY_POWER_COMPLETE
exit
