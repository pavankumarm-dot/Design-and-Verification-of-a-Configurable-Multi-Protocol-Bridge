set repo_root [file dirname [file dirname [file normalize [info script]]]]
set rtl_sources {}
foreach name {
    uart_tx uart_rx spi_master spi_slave i2c_master i2c_slave
    fifo config_register protocol_router bridge_controller reset_synchronizer bridge_top
} {
    set path [file join $repo_root rtl ${name}.sv]
    if {![file isfile $path] || [file tail $path] eq "design.sv" ||
        [file dirname [file normalize $path]] ne [file join $repo_root rtl]} {
        error "Invalid modular RTL source: $path"
    }
    lappend rtl_sources $path
}
if {[llength [lsort -unique $rtl_sources]] != 12} {error "Expected twelve unique RTL files"}
