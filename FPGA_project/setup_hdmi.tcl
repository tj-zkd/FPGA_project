set base [file dirname [file normalize [info script]]]
open_project $base/FPGA_project.xpr
set_property ip_repo_paths [list $base/vendor_ip] [current_project]
update_ip_catalog
if {[llength [get_ips -quiet rgb2dvi_0]] == 0} {
 create_ip -name rgb2dvi -vendor digilentinc.com -library ip -version 1.3 -module_name rgb2dvi_0
}
if {[llength [get_ips -quiet video_clock]] == 0} {
 create_ip -name clk_wiz -vendor xilinx.com -library ip -version 6.0 -module_name video_clock
}
set_property -dict [list CONFIG.PRIM_IN_FREQ {50} CONFIG.CLKOUT1_REQUESTED_OUT_FREQ {74.25} CONFIG.CLKOUT2_USED {true} CONFIG.CLKOUT2_REQUESTED_OUT_FREQ {371.25} CONFIG.NUM_OUT_CLKS {2}] [get_ips video_clock]
generate_target all [get_ips]
set_property top design_file [get_filesets sources_1]
update_compile_order -fileset sources_1
# Direct build avoids Windows Script Host dependencies in launch_runs.
set_property generate_synth_checkpoint false [get_files *.xci]
# MMCM already derives both clocks from the 50 MHz reference.
# Vendor SerialClk constraint incorrectly derives one sibling MMCM output
# from another; retain the MMCM's automatic clock derivation instead.
set_property USED_IN_SYNTHESIS false [get_files *rgb2dvi_clocks.xdc]
set_property USED_IN_IMPLEMENTATION false [get_files *rgb2dvi_clocks.xdc]
synth_design -top design_file -part xc7z020clg400-2
opt_design
place_design
route_design
report_timing_summary -file $base/hdmi_timing_summary.txt
report_drc -file $base/hdmi_drc.txt
write_checkpoint -force $base/hdmi_routed.dcp
write_bitstream -force $base/hdmi_text_1080p30.bit
close_project
