source [file join [file dirname [info script]] rtl_sources.tcl]
if {[llength $argv] != 1} {error "Usage: probe_spi_reset.tcl <installed-part>"}
set part [lindex $argv 0]
if {![regexp {^[a-z0-9-]+$} $part] || [llength [get_parts -quiet $part]] != 1} {error "Invalid part: $part"}
read_verilog -sv [lsearch -inline -glob $rtl_sources */spi_master.sv]
synth_design -top spi_master -part $part -mode out_of_context
report_utilization
write_verilog -force spi_master_synth.v
puts "SPI_SYNTH_COMPLETE"
