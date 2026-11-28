lassign $argv mode checkpoint frequency
set root [file dirname [file dirname [file normalize [info script]]]]
set period [format %.9f [expr {1000.0 / $frequency}]]
proc verify_clock {period} {
    set clock [get_clocks -quiet bridge_clk]
    if {[llength [get_clocks -quiet]] != 1 || [llength $clock] != 1 ||
        [get_clocks -of_objects [get_ports clk]] ne "bridge_clk" ||
        abs([get_property PERIOD $clock]-$period)>0.00051} {
        error "Unexpected clock inventory or period"
    }
}
if {$mode eq "implement"} {
    source [file join $root scripts rtl_sources.tcl]
    read_verilog -sv $rtl_sources
    set f [open experiment.xdc w]
    puts $f "create_clock -name bridge_clk -period $period \[get_ports clk\]"
    close $f
    read_xdc experiment.xdc
    synth_design -top bridge_top -part xc7a35tcpg236-1
    write_checkpoint bridge_top_synth.dcp
    file mkdir synthesized
    write_verilog -mode funcsim synthesized/bridge_top_funcsim.v
    opt_design
    place_design
    route_design
    write_checkpoint bridge_top_routed.dcp
    write_verilog -mode funcsim bridge_top_funcsim.v
} else {
    open_checkpoint $checkpoint
    verify_clock 10.0
    if {$mode eq "fixed" && $frequency != 100} {
        create_clock -name bridge_clk -period $period [get_ports clk]
    }
}
if {[get_property PART [current_design]] ne "xc7a35tcpg236-1" ||
    [get_property TOP [current_design]] ne "bridge_top" ||
    [llength [get_ports]] != 55} {error "Invalid checkpoint identity"}
verify_clock $period
report_clocks -file clocks.rpt
report_route_status -file route_status.rpt
report_timing_summary -report_unconstrained -file timing_summary.rpt
report_pulse_width -file pulse_width.rpt
report_utilization -file utilization.rpt
report_utilization -hierarchical -file hierarchical_utilization.rpt
set f [open clock_period.txt w]
puts $f [get_property PERIOD [get_clocks bridge_clk]]
close $f
foreach {kind delay} {setup max hold min} {
    report_timing -delay_type $delay -max_paths 20 -input_pins -path_type full_clock_expanded -file ${kind}_paths.rpt
    set paths [get_timing_paths -delay_type $delay -max_paths 20]
    if {[llength $paths] == 0} {error "Missing $kind paths"}
    if {$mode eq "reference"} {
        set fields {STARTPOINT_PIN ENDPOINT_PIN GROUP STARTPOINT_CLOCK ENDPOINT_CLOCK STARTPOINT_CLOCK_EDGE ENDPOINT_CLOCK_EDGE CORNER LOGIC_LEVELS DATAPATH_LOGIC_DELAY DATAPATH_NET_DELAY ARRIVAL_TIME REQUIRED_TIME SKEW UNCERTAINTY SLACK}
        set csv [open critical_${kind}_paths.csv w]
        puts $csv [join $fields ,]
        foreach path $paths {
            set values {}
            foreach field $fields {lappend values [get_property $field $path]}
            puts $csv [join $values ,]
        }
        close $csv
        report_property [lindex $paths 0] -file ${kind}_properties.rpt
    }
}
source [file join $root scripts stage6br_reset_paths.tcl]
if {$mode ne "fixed"} {
    report_power -file vectorless_power.rpt
}
puts "STAGE7_COMPLETE $mode $frequency"
exit
