set_property SRC_FILE_INFO {cfile:e:/FPGA/FPGA_project/FPGA_project/FPGA_project.srcs/sources_1/ip/video_clock/video_clock.xdc rfile:../FPGA_project/FPGA_project.srcs/sources_1/ip/video_clock/video_clock.xdc id:1 order:EARLY scoped_inst:clocks/inst} [current_design]
set_property SRC_FILE_INFO {cfile:E:/FPGA/FPGA_project/FPGA_project/FPGA_project.srcs/constrs_1/new/constrains_file.xdc rfile:../FPGA_project/FPGA_project.srcs/constrs_1/new/constrains_file.xdc id:2} [current_design]
current_instance clocks/inst
set_property src_info {type:SCOPED_XDC file:1 line:57 export:INPUT save:INPUT read:READ} [current_design]
set_input_jitter [get_clocks -of_objects [get_ports clk_in1]] 0.2
current_instance
set_property src_info {type:XDC file:2 line:1 export:INPUT save:INPUT read:READ} [current_design]
set_property PACKAGE_PIN U18 [get_ports {sys_clk}]
set_property src_info {type:XDC file:2 line:5 export:INPUT save:INPUT read:READ} [current_design]
set_property PACKAGE_PIN N18 [get_ports TMDS_clk_p]
set_property src_info {type:XDC file:2 line:8 export:INPUT save:INPUT read:READ} [current_design]
set_property PACKAGE_PIN V20 [get_ports {TMDS_data_p[0]}]
set_property src_info {type:XDC file:2 line:11 export:INPUT save:INPUT read:READ} [current_design]
set_property PACKAGE_PIN T20 [get_ports {TMDS_data_p[1]}]
set_property src_info {type:XDC file:2 line:14 export:INPUT save:INPUT read:READ} [current_design]
set_property PACKAGE_PIN N20 [get_ports {TMDS_data_p[2]}]
set_property src_info {type:XDC file:2 line:16 export:INPUT save:INPUT read:READ} [current_design]
set_property PACKAGE_PIN V16 [get_ports hdmi_oen]
