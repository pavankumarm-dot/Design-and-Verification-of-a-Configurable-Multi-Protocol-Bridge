lassign $argv checkpoint
open_checkpoint $checkpoint
help read_saif
puts "VCD_IMPORT_TCL=[info commands read_vcd]"
puts "CARRY4_BEL_SITES=[llength [get_bels -quiet -filter {TYPE == CARRY4}]]"
puts "SLICEM_PHYSICAL_SITES=[llength [get_sites -quiet -filter {SITE_TYPE == SLICEM}]]"
puts "ALL_PHYSICAL_SLICE_SITES=[llength [get_sites -quiet -filter {SITE_TYPE == SLICEM || SITE_TYPE == SLICEL}]]"
puts STAGE7_CAPABILITIES_COMPLETE
exit
