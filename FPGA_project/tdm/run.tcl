set_param general.maxThreads 4
set_param synth.maxThreads 4
set base [pwd]
file mkdir tdm/out
set fd [open setup_usb_host.tcl]
set script [read $fd]
close $fd
set script [string map [list {set base [file dirname [file normalize [info script]]]} {set base [pwd]} {route_design
} {route_design
report_utilization -hierarchical -hierarchical_depth 3 -file tdm/out/hier.txt
} {$base/usb_} {$base/tdm/out/usb_} {$base/junko_usb_bd.bit} {$base/tdm/out/junko_usb_bd.bit}] $script]
set script [string map [list {$base/tdm/out/usb_host_control/board_ddr.tcl} {$base/usb_host_control/board_ddr.tcl}] $script]
file mkdir tdm/out/usb_host_control
eval $script

