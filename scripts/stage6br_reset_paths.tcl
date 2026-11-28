# Inspect the routed reset distribution and every downstream timing endpoint.
set launch [get_cells -hierarchical -filter {NAME == "u_reset/release_pipe_reg[1]"}]
set first [get_cells -hierarchical -filter {NAME == "u_reset/release_pipe_reg[0]"}]
if {[llength $launch] != 1 || [llength $first] != 1} {error "Missing reset pipeline cells"}
set out [get_pins -of_objects $launch -filter {REF_PIN_NAME == Q}]
set first_q [get_pins -of_objects $first -filter {REF_PIN_NAME == Q}]
set stage_d [get_pins -of_objects $launch -filter {REF_PIN_NAME == D}]
set external [lsort [all_fanout -flat -endpoints_only -from [get_ports rst_n]]]
set downstream [lsort [all_fanout -flat -endpoints_only -from $out]]
set ext_in [open external_reset_endpoints.csv w]
puts $ext_in "Pin,Cell,Primitive,Site,Bel,AsyncReg,Clock,Net"
foreach pin $external {
    set cell [get_cells -of_objects $pin]
    puts $ext_in "$pin,$cell,[get_property REF_NAME $cell],[get_property LOC $cell],[get_property BEL $cell],[get_property ASYNC_REG $cell],[get_pins -of_objects $cell -filter {REF_PIN_NAME == C}],[get_nets -of_objects $pin]"
}
close $ext_in
if {[llength $external] != 2 || [llength $downstream] == 0} {error "Unexpected external or downstream reset fanout"}
foreach pin $external {
    if {$pin ni [list "$first/CLR" "$launch/CLR"]} {error "Unexpected external reset endpoint $pin"}
}
set f [open downstream_reset_paths.csv w]
puts $f "Pin,RecoverySlackNs,RemovalSlackNs,MaxDatapathNs,MinDatapathNs"
foreach pin $downstream {
    if {![regexp {/(CLR|PRE)$} $pin]} {error "Unexpected downstream reset endpoint $pin"}
    set recovery [get_timing_paths -from $launch -to $pin -delay_type max -max_paths 1]
    set removal [get_timing_paths -from $launch -to $pin -delay_type min -max_paths 1]
    if {[llength $recovery] != 1 || [llength $removal] != 1} {error "Untimed reset pin $pin"}
    puts $f "$pin,[get_property SLACK $recovery],[get_property SLACK $removal],[get_property DATAPATH_DELAY $recovery],[get_property DATAPATH_DELAY $removal]"
}
close $f
report_timing -from $launch -to $downstream -delay_type max -max_paths 15 -input_pins -path_type full_clock_expanded -file reset_recovery.rpt
report_timing -from $launch -to $downstream -delay_type min -max_paths 15 -input_pins -path_type full_clock_expanded -file reset_removal.rpt
report_timing -from $first -to $stage_d -delay_type min_max -input_pins -path_type full_clock_expanded -file reset_interstage.rpt
report_timing -from [get_ports rst_n] -to $external -delay_type min_max -input_pins -path_type full_clock_expanded -file external_reset_timing.rpt
report_pulse_width -file reset_clock_pulse_width.rpt
report_exceptions -file reset_exceptions.rpt
puts "STAGE6BR_EXTERNAL_RESET_ENDPOINTS=[llength $external]"
puts "STAGE6BR_DOWNSTREAM_RESET_ENDPOINTS=[llength $downstream]"
