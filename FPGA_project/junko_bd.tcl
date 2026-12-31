if {![llength [get_bd_cells -quiet trig]]} {
set trig [create_bd_cell -type ip -vlnv xilinx.com:ip:cordic:6.0 trig]
set_property -dict {CONFIG.Functional_Selection Sin_and_Cos CONFIG.Phase_Format Scaled_Radians CONFIG.Input_Width 16 CONFIG.Output_Width 16 CONFIG.Round_Mode Nearest_Even CONFIG.ARESETN true} $trig
proc expose_signal {pin name} {
 set p [get_bd_pins $pin]
 set args [list -dir [get_property DIR $p]]
 if {[get_property LEFT $p] ne ""} {lappend args -from [get_property LEFT $p] -to [get_property RIGHT $p]}
 connect_bd_net $p [create_bd_port {*}$args $name]
}
foreach {pin name} {s_axis_phase_tvalid rot_start s_axis_phase_tdata rot_angle m_axis_dout_tvalid rot_done m_axis_dout_tdata rot_result} {expose_signal trig/$pin $name}
connect_bd_net [get_bd_pins rst/peripheral_aresetn] [get_bd_pins trig/aresetn]
foreach axis {x y} {
 set m [create_bd_cell -type ip -vlnv xilinx.com:ip:xbip_dsp48_macro:3.0 mac_$axis]
 set_property CONFIG.instruction1 A*B+C $m
 puts [get_bd_pins mac_$axis/*]
 foreach pin {A B C P} {expose_signal mac_$axis/$pin mac_${axis}_$pin}
}
set_property CONFIG.PCW_USE_S_AXI_HP0 1 [get_bd_cells ps7]
connect_bd_net [get_bd_pins clocks/clk_out1] [get_bd_pins ps7/S_AXI_HP0_ACLK] [get_bd_pins trig/aclk] [get_bd_pins mac_x/CLK] [get_bd_pins mac_y/CLK]
make_bd_intf_pins_external [get_bd_intf_pins ps7/S_AXI_HP0]
set_property CONFIG.ASSOCIATED_BUSIF S_AXI_HP0_0 [get_bd_ports pclk]
assign_bd_address
validate_bd_design
regenerate_bd_layout
save_bd_design
}

if {![llength [get_bd_intf_ports -quiet S_AXI_HP1_0]]} {
 set_property CONFIG.PCW_USE_S_AXI_HP1 1 [get_bd_cells ps7]
 connect_bd_net [get_bd_pins clocks/clk_out1] [get_bd_pins ps7/S_AXI_HP1_ACLK]
 make_bd_intf_pins_external [get_bd_intf_pins ps7/S_AXI_HP1]
}
set_property CONFIG.ASSOCIATED_BUSIF S_AXI_HP0_0:S_AXI_HP1_0 [get_bd_ports pclk]
assign_bd_address
