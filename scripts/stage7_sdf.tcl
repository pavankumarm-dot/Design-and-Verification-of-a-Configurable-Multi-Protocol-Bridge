lassign $argv checkpoint
open_checkpoint $checkpoint
write_verilog -mode timesim -sdf_anno false bridge_top_timesim.v
write_sdf bridge_top_timesim.sdf
puts STAGE7_SDF_WRITTEN
exit
