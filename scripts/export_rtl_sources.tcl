source [file join [file dirname [info script]] rtl_sources.tcl]
foreach path $rtl_sources {puts "RTL_SOURCE=$path"}
exit
