set base [file dirname [file normalize [info script]]]
open_project $base/FPGA_project.xpr
set dir $base/vendor_ip/junko_pcm
set c [ipx::create_core local.org user junko_pcm 1.0]
set_property root_directory $dir $c
set_property supported_families {zynq Production} $c
set_property taxonomy {/Video_and_Image_Processing} $c
set_property display_name {Junko HDMI TX - 48 kHz stereo PCM} $c
set_property description {hdl-util HDMI VIC 1 for AX7020, RGB plus audio} $c
foreach kind {xilinx_anylanguagesynthesis xilinx_anylanguagebehavioralsimulation} {
 set g [ipx::add_file_group -type $kind $kind $c]
 foreach f [glob -directory $dir/hdl *.sv *.v] {
  set obj [ipx::add_file hdl/[file tail $f] $g]
  set_property type [expr {[file extension $f] eq ".sv" ? "systemVerilogSource" : "verilogSource"}] $obj
  set_property library_name xil_defaultlib $obj
 }
 set_property model_name junko_pcm $g
}
foreach {name direction width} {pcm_in in 32 sample_ce out 1 PixelClk in 1 SerialClk in 1 aRst_n in 1 vid_pData in 24 vid_pVDE in 1 vid_pHSync in 1 vid_pVSync in 1 oen out 1 TMDS_Clk_p out 1 TMDS_Clk_n out 1 TMDS_Data_p out 3 TMDS_Data_n out 3} {
 set p [ipx::add_port $name $c]
 set_property direction $direction $p
 set_property type_name [expr {$width>1 ? "std_logic_vector" : "std_logic"}] $p
 if {$width>1} {set_property size_left [expr {$width-1}] $p;set_property size_right 0 $p}
}
ipx::create_xgui_files $c
ipx::update_checksums $c
ipx::check_integrity $c
ipx::save_core $c
update_ip_catalog -rebuild
puts [get_ipdefs *junko_pcm*]
close_project
