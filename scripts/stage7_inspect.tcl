lassign $argv checkpoint
open_checkpoint $checkpoint
source [file join [file dirname [info script]] stage7_synchronizers.tcl]
set f [open routed_ports.csv w]
puts $f "Port,Direction"
foreach port [lsort [get_ports]] {puts $f "$port,[get_property DIRECTION $port]"}
close $f
report_power -file inspection_power.rpt
report_switching_activity -file switching_activity.rpt [get_ports]
puts STAGE7_INSPECTION_COMPLETE
exit
