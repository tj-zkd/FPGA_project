set_param general.maxThreads 4
set_param synth.maxThreads 4
set base [pwd]
file mkdir rv/out
set fd [open setup_usb_host.tcl]
set script [read $fd]
close $fd
set script [string map [list {set base [file dirname [file normalize [info script]]]} {set base [pwd]} {route_design
} {route_design
report_utilization -hierarchical -hierarchical_depth 3 -file rv/out/hier.txt
} {$base/usb_} {$base/rv/out/usb_} {$base/junko_usb_bd.bit} {$base/rv/out/junko_usb_bd.bit}] $script]
set script [string map [list {$base/rv/out/usb_host_control/board_ddr.tcl} {$base/usb_host_control/board_ddr.tcl}] $script]
file mkdir rv/out/usb_host_control
eval $script
