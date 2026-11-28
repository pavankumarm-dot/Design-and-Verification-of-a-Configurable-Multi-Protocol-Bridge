lassign $argv phase input revision
open_checkpoint $input
if {[get_property PART [current_design]] ne "xc7a35tcpg236-1" || [get_property TOP [current_design]] ne "bridge_top"} {error "Incorrect checkpoint identity"}
if {[llength [get_clocks]] != 1 || [get_property PERIOD [get_clocks bridge_clk]] != 10.0 || [get_clocks -of_objects [get_ports clk]] ne "bridge_clk"} {error "Incorrect clock"}
if {[llength [get_ports]] != 55} {error "Incorrect port inventory"}
proc snapshot {name} {
    report_utilization -file ${name}_utilization.rpt
    report_timing_summary -report_unconstrained -file ${name}_timing_summary.rpt
}
proc physical {name} {
    global revision
    set f [open ${name}_cells.csv w]
    puts $f "Cell,Primitive,Site,Bel,AsyncReg"
    foreach c [lsort [get_cells -hierarchical -filter {IS_PRIMITIVE == 1}]] {
        puts $f "$c,[get_property REF_NAME $c],[get_property LOC $c],[get_property BEL $c],[get_property -quiet ASYNC_REG $c]"
    }
    close $f
    set f [open ${name}_synchronizers.csv w]
    puts $f "First,Second,Primitive1,Primitive2,Site1,Site2,BEL1,BEL2,Clock,Net,SetupNs,HoldNs"
    set pairs {
        {u_urx/rx_m u_urx/rx_s} {u_ss/sclk_s1 u_ss/sclk_s2}
        {u_ss/cs_s1 u_ss/cs_s2} {u_ss/mosi_s1 u_ss/mosi_s2}
        {u_im/sda_m u_im/sda_s} {u_is/scl_m u_is/scl_s} {u_is/sda_m u_is/sda_s}
    }
    if {$revision eq "reset_hardened"} {
        lappend pairs {{u_reset/release_pipe[0]} {u_reset/release_pipe[1]}}
    }
    foreach pair $pairs {
        lassign $pair a b
        foreach variable {a b} {
            set value [set $variable]
            if {![regsub {\[([01])\]$} $value {_reg[\1]} value]} {append value _reg}
            set $variable $value
        }
        set a [get_cells -hierarchical -filter [format {NAME == "%s"} $a]]
        set b [get_cells -hierarchical -filter [format {NAME == "%s"} $b]]
        if {[llength $a]!=1 || [llength $b]!=1 || ![get_property ASYNC_REG $a] || ![get_property ASYNC_REG $b]} {error "Synchronizer missing $pair"}
        set q [get_pins -of_objects $a -filter {REF_PIN_NAME == Q}]
        set d [get_pins -of_objects $b -filter {REF_PIN_NAME == D}]
        set net [get_nets -of_objects $q]
        if {$net ne [get_nets -of_objects $d]} {error "Unexpected synchronizer connectivity $pair"}
        set clk [get_clocks -of_objects [get_pins -of_objects $a -filter {REF_PIN_NAME == C}]]
        if {$clk ne "bridge_clk" || $clk ne [get_clocks -of_objects [get_pins -of_objects $b -filter {REF_PIN_NAME == C}]]} {error "Unexpected synchronizer clock"}
        set setup [get_timing_paths -from $a -to $d -delay_type max -max_paths 1]
        set hold [get_timing_paths -from $a -to $d -delay_type min -max_paths 1]
        if {[llength $setup]!=1 || [llength $hold]!=1} {error "Untimed interstage path $pair"}
        puts $f "$a,$b,[get_property REF_NAME $a],[get_property REF_NAME $b],[get_property LOC $a],[get_property LOC $b],[get_property BEL $a],[get_property BEL $b],$clk,$net,[get_property SLACK $setup],[get_property SLACK $hold]"
    }
    close $f
}
switch $phase {
    validate {
        snapshot synthesized
        report_clocks -file synthesized_clocks.rpt
        check_timing -verbose -file synthesized_checks.rpt
        set f [open rtl_port_inventory.csv w]
        puts $f "Port,Direction"
        foreach p [lsort [get_ports]] {puts $f "$p,[get_property DIRECTION $p]"}
        close $f
        puts "CLOCKED_REGISTERS=[llength [all_registers -clock bridge_clk]]"
    }
    place {
        opt_design
        write_checkpoint bridge_top_optimized.dcp
        snapshot optimized
        puts STAGE6_OPT_PASS
        place_design
        write_checkpoint bridge_top_placed.dcp
        snapshot placed
        report_design_analysis -congestion -file placed_congestion.rpt
        physical placed
    }
    placed_reports {
        physical placed
    }
    route {
        route_design
        write_checkpoint bridge_top_routed.dcp
    }
    reports {
        report_route_status -file route_status.rpt
        snapshot routed
        report_utilization -hierarchical -file routed_hierarchical_utilization.rpt
        report_timing -delay_type max -max_paths 10 -file routed_setup_paths.rpt
        report_timing -delay_type min -max_paths 10 -file routed_hold_paths.rpt
        report_clocks -file routed_clocks.rpt
        report_clock_interaction -file clock_interaction.rpt
        check_timing -verbose -file unconstrained_path_inventory.txt
        report_drc -file drc.rpt
        report_methodology -file methodology.rpt
        report_cdc -details -file cdc.rpt
        physical routed
        if {$revision eq "reset_hardened"} {
            source [file join [file dirname [info script]] stage6br_reset_paths.tcl]
        }
        set f [open reset_endpoints.txt w]
        foreach p [lsort [all_fanout -flat -endpoints_only -from [get_ports rst_n]]] {puts $f $p}
        close $f
        write_verilog -mode funcsim bridge_top_funcsim.v
        write_verilog -mode timesim -sdf_anno false bridge_top_timesim.v
        write_sdf bridge_top_timesim.sdf
    }
    default {error "Invalid phase $phase"}
}
puts "STAGE6_PASS $phase"
exit
