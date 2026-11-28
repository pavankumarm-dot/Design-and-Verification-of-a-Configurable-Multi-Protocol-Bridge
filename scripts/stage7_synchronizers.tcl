# Inventory each marked direct register-to-register chain by routed connectivity.
set async_regs [get_cells -hierarchical -filter {IS_PRIMITIVE == 1 && ASYNC_REG == TRUE}]
if {[llength $async_regs] != 16} {error "Expected 16 ASYNC_REG primitives"}
set file [open synchronizer_inventory.csv w]
puts $file "First,Second,FirstSite,SecondSite,Net,SetupNs,HoldNs"
set seen {}
foreach first [lsort $async_regs] {
    set net [get_nets -quiet -of_objects [get_pins -of_objects $first -filter {REF_PIN_NAME == Q}]]
    if {[llength $net] != 1} {continue}
    foreach pin [get_pins -leaf -of_objects $net -filter {REF_PIN_NAME == D}] {
        set second [get_cells -of_objects $pin]
        if {$second ni $async_regs} {continue}
        if {$first in $seen || $second in $seen} {error "Non-disjoint synchronizer pairs"}
        lappend seen $first $second
        set a [get_timing_paths -from $first -to $pin -delay_type max -max_paths 1]
        set b [get_timing_paths -from $first -to $pin -delay_type min -max_paths 1]
        if {[llength $a] != 1 || [llength $b] != 1} {error "Untimed synchronizer $first"}
        puts $file "$first,$second,[get_property LOC $first],[get_property LOC $second],$net,[get_property SLACK $a],[get_property SLACK $b]"
    }
}
close $file
if {[llength $seen] != 16} {error "Expected eight disjoint synchronizer pairs"}

