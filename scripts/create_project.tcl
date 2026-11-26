source [file join [file dirname [info script]] rtl_sources.tcl]
if {[llength $argv] != 1} {
    puts stderr "ERROR: Usage: create_project.tcl <installed-part>"
    exit 2
}
set part [lindex $argv 0]
if {![regexp {^[a-z0-9-]+$} $part] || [llength [get_parts -quiet $part]] != 1} {
    puts stderr "ERROR: No unique installed part matches $part"
    exit 2
}
set output [file join $repo_root build stage1 projects "$part-[clock microseconds]-[pid]"]
create_project bridge $output -part $part
add_files -fileset sources_1 $rtl_sources
set_property file_type SystemVerilog [get_files -of_objects [get_filesets sources_1]]
set_property top bridge_top [get_filesets sources_1]
set tb [file join $repo_root testbench.sv]
add_files -fileset sim_1 $tb
set_property file_type SystemVerilog [get_files $tb]
set_property used_in_synthesis false [get_files $tb]
set_property include_dirs [list $repo_root] [get_filesets sim_1]
set_property top tb_top [get_filesets sim_1]
set_property target_simulator XSim [current_project]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
puts "PROJECT_PATH=$output"
puts "RTL_TOP=[get_property top [get_filesets sources_1]]"
puts "SIM_TOP=[get_property top [get_filesets sim_1]]"
puts "SIM_INCLUDE_DIRS=[get_property include_dirs [get_filesets sim_1]]"
puts "PROJECT_PART=[get_property part [current_project]]"
puts "SYNTHESIS_ORDER=[get_files -compile_order sources -used_in synthesis]"
puts "SIMULATION_ORDER=[get_files -compile_order sources -used_in simulation -of_objects [get_filesets sim_1]]"
close_project
