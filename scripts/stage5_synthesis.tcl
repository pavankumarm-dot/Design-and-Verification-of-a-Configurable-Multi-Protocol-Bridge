# Non-project flow. Run each phase in a separate Vivado process.
set phase [lindex $argv 0]
set part xc7a35tcpg236-1
set top bridge_top
set root [file dirname [file dirname [file normalize [info script]]]]
set checkpoint [file normalize bridge_top_synth.dcp]
proc optional_report {name args} {
    if {[catch {uplevel 1 $args} message]} {
        puts "OPTIONAL_REPORT_UNAVAILABLE $name $message"
    }
}
if {$phase in {elaborate synth}} {
    source [file join $root scripts rtl_sources.tcl]
    if {[llength [get_parts -quiet $part]] != 1} {error "Missing part $part"}
    report_property [get_parts $part] -file device_information.txt
    foreach src $rtl_sources {puts "STAGE5_RTL=$src"}
    read_verilog -sv $rtl_sources
    if {$phase eq "elaborate"} {
        synth_design -rtl -top $top -part $part -name stage5_rtl
        set fp [open rtl_hierarchy.txt w]
        puts $fp "$top"
        foreach cell [lsort [get_cells -quiet -hierarchical -filter {IS_PRIMITIVE == 0}]] {
            puts $fp "$cell [get_property REF_NAME $cell]"
        }
        close $fp
        set fp [open rtl_port_inventory.csv w]
        puts $fp "Port,Direction"
        foreach port [lsort [get_ports]] {puts $fp "$port,[get_property DIRECTION $port]"}
        close $fp
        puts STAGE5_RTL_ELABORATION_PASS
    } else {
        set xdc [file join $root constraints bridge_reference.xdc]
        puts "STAGE5_XDC=$xdc"
        read_xdc $xdc
        puts "STAGE5_SYNTH_START=[clock format [clock seconds]]"
        synth_design -top $top -part $part
        write_checkpoint $checkpoint
        report_utilization -file synthesis_utilization.rpt
        puts "STAGE5_SYNTH_COMPLETE=[clock format [clock seconds]]"
        puts STAGE5_SYNTH_PASS
    }
} elseif {$phase eq "reports"} {
    open_checkpoint $checkpoint
    report_property [current_design] -file checkpoint_design_properties.txt
    if {[get_property PART [current_design]] ne $part || [get_property TOP [current_design]] ne $top} {error "Unexpected checkpoint part or top"}
    puts "STAGE5_CHECKPOINT_DESIGN=[current_design]"
    set clk [get_clocks bridge_clk]
    if {[llength $clk] != 1 || abs([get_property PERIOD $clk] - 10.0)>0.001} {error "Missing reference clock"}
    report_utilization -file utilization.rpt
    report_utilization -hierarchical -hierarchical_depth 10 -file hierarchical_utilization.rpt
    puts "STAGE5_CARRY4_SITES=[llength [get_bels -quiet -filter {TYPE == CARRY4}]]"
    report_clocks -file clocks.rpt
    report_timing_summary -report_unconstrained -file synthesis_timing_summary.rpt
    report_timing -delay_type min_max -max_paths 10 -file synthesis_timing_paths.rpt
    check_timing -verbose -file unconstrained_path_inventory.txt
    optional_report clock_interaction report_clock_interaction -file clock_interaction.rpt
    optional_report cdc report_cdc -details -file cdc.rpt
    optional_report methodology report_methodology -file methodology.rpt
    set fp [open synthesized_cells.csv w]
    puts $fp "Cell,Primitive,AsyncReg"
    foreach cell [lsort [get_cells -hierarchical -filter {IS_PRIMITIVE == 1}]] {
        puts $fp "$cell,[get_property REF_NAME $cell],[get_property -quiet ASYNC_REG $cell]"
    }
    close $fp
    set fp [open synchronizer_connections.csv w]
    puts $fp "Cell,Pin,Net"
    foreach cell [lsort [get_cells -hierarchical -filter {ASYNC_REG == TRUE}]] {
        foreach pin [lsort [get_pins -of_objects $cell]] {
            puts $fp "$cell,$pin,[join [get_nets -quiet -of_objects $pin] {;}]"
        }
    }
    close $fp
    write_verilog -mode funcsim bridge_top_funcsim.v
    puts STAGE5_CHECKPOINT_AND_NETLIST_PASS
} else {
    error "Unexpected phase: $phase"
}
exit
