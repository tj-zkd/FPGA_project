if {![llength [get_bd_cells -quiet clocks]]} {
proc ip {name type args} {
 set obj [create_bd_cell -type ip -vlnv xilinx.com:ip:$type $name]
 if {[llength $args]} {set_property -dict $args $obj}
}
proc link {args} {
 set pins {}
 foreach p $args {
 if {[string first / $p]<0} {lappend pins [get_bd_ports $p]} else {lappend pins [get_bd_pins $p]}
 }
 connect_bd_net {*}$pins
}
ip clocks clk_wiz:6.0 CONFIG.PRIM_IN_FREQ 50 CONFIG.CLKOUT1_REQUESTED_OUT_FREQ 25.2 CONFIG.CLKOUT2_USED true CONFIG.CLKOUT2_REQUESTED_OUT_FREQ 126 CONFIG.NUM_OUT_CLKS 2 CONFIG.USE_RESET false
ip rst proc_sys_reset:5.0
ip low xlconstant:1.1 CONFIG.CONST_VAL 0
ip high xlconstant:1.1 CONFIG.CONST_VAL 1
ip timing v_tc:6.1 CONFIG.HAS_AXI4_LITE false CONFIG.enable_detection false CONFIG.VIDEO_MODE Custom CONFIG.GEN_HACTIVE_SIZE 640 CONFIG.GEN_VACTIVE_SIZE 480 CONFIG.GEN_HFRAME_SIZE 800 CONFIG.GEN_F0_VFRAME_SIZE 525 CONFIG.GEN_HSYNC_START 656 CONFIG.GEN_HSYNC_END 752 CONFIG.GEN_F0_VSYNC_VSTART 490 CONFIG.GEN_F0_VSYNC_VEND 492 CONFIG.GEN_F0_VBLANK_HSTART 640 CONFIG.GEN_F0_VBLANK_HEND 640 CONFIG.GEN_F0_VSYNC_HSTART 640 CONFIG.GEN_F0_VSYNC_HEND 640 CONFIG.GEN_HSYNC_POLARITY Low CONFIG.GEN_VSYNC_POLARITY Low
set enc [create_bd_cell -type ip -vlnv local.org:user:junko_pcm:1.0 encoder]
connect_bd_net [create_bd_port -dir I -from 31 -to 0 pcm_in] [get_bd_pins encoder/pcm_in]
connect_bd_net [create_bd_port -dir O sample_ce] [get_bd_pins encoder/sample_ce]

set_property CONFIG.FREQ_HZ 50000000 [create_bd_port -dir I -type clk sys_clk]
create_bd_port -dir O -type clk pclk
set_property CONFIG.POLARITY ACTIVE_LOW [create_bd_port -dir O -type rst reset_n]
foreach n {hs vs de hdmi_oen TMDS_clk_p TMDS_clk_n} {create_bd_port -dir O $n}
foreach n {TMDS_data_p TMDS_data_n} {create_bd_port -dir O -from 2 -to 0 $n}
foreach n {hs_pipe vs_pipe de_pipe} {create_bd_port -dir I $n}
create_bd_port -dir I -from 23 -to 0 rgb
link sys_clk clocks/clk_in1
link clocks/clk_out1 pclk timing/clk encoder/PixelClk rst/slowest_sync_clk
link clocks/clk_out2 encoder/SerialClk
link clocks/locked rst/dcm_locked
link low/dout rst/mb_debug_sys_rst
link high/dout rst/ext_reset_in rst/aux_reset_in timing/clken timing/gen_clken
link rst/peripheral_aresetn reset_n timing/resetn encoder/aRst_n
foreach {p q} {hs timing/hsync_out vs timing/vsync_out de timing/active_video_out hdmi_oen encoder/oen TMDS_clk_p encoder/TMDS_Clk_p TMDS_clk_n encoder/TMDS_Clk_n TMDS_data_p encoder/TMDS_Data_p TMDS_data_n encoder/TMDS_Data_n rgb encoder/vid_pData hs_pipe encoder/vid_pHSync vs_pipe encoder/vid_pVSync de_pipe encoder/vid_pVDE} {link $p $q}
validate_bd_design
regenerate_bd_layout
save_bd_design
}


# Upgrade the historical DVI encoder in place, retaining the board-level pinout.
if {[get_property VLNV [get_bd_cells encoder]] in {digilentinc.com:ip:rgb2dvi:1.3 local.org:user:junko_hdmi:1.0}} {
 set endpoints {}
 foreach pin [get_bd_pins encoder/*] {
  set net [get_bd_nets -quiet -of_objects $pin]
  if {[llength $net]} {
   set peers [concat [get_bd_ports -quiet -of_objects $net] [get_bd_pins -quiet -of_objects $net]]
   foreach other $peers {
    if {$other ne $pin} {lappend endpoints [file tail $pin] $other;break}
   }
  }
 }
 delete_bd_objs [get_bd_cells encoder]
 create_bd_cell -type ip -vlnv local.org:user:junko_pcm:1.0 encoder
connect_bd_net [create_bd_port -dir I -from 31 -to 0 pcm_in] [get_bd_pins encoder/pcm_in]
connect_bd_net [create_bd_port -dir O sample_ce] [get_bd_pins encoder/sample_ce]
 foreach {pin other} $endpoints {
  set peer [get_bd_ports -quiet $other]
  if {![llength $peer]} {set peer [get_bd_pins $other]}
  connect_bd_net $peer [get_bd_pins encoder/$pin]
 }
 foreach pin [get_bd_pins encoder/*] {
  if {![llength [get_bd_nets -quiet -of_objects $pin]]} {error "Unconnected HDMI pin $pin"}
 }
 validate_bd_design
 regenerate_bd_layout
 save_bd_design
}
