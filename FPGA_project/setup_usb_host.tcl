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
set_property -dict [list CONFIG.PRIM_IN_FREQ {50} CONFIG.CLKOUT1_REQUESTED_OUT_FREQ {74.25} CONFIG.CLKOUT2_USED {true} CONFIG.CLKOUT2_REQUESTED_OUT_FREQ {371.25} CONFIG.CLKOUT3_USED {true} CONFIG.CLKOUT3_REQUESTED_OUT_FREQ {37.125} CONFIG.NUM_OUT_CLKS {3}] [get_ips video_clock]

if {[llength [get_files -quiet */uart_ps.bd]] == 0} {
 create_bd_design uart_ps
 set ps [create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7:5.5 ps7]
 set_property -dict [list CONFIG.PCW_USE_M_AXI_GP0 {0} CONFIG.PCW_EN_CLK0_PORT {0} CONFIG.PCW_EN_RST0_PORT {0} CONFIG.PCW_EN_DDR {0} CONFIG.PCW_UART1_PERIPHERAL_ENABLE {1} CONFIG.PCW_UART1_UART1_IO {MIO 48 .. 49} CONFIG.PCW_UART_PERIPHERAL_FREQMHZ {100} CONFIG.PCW_GPIO_EMIO_GPIO_ENABLE {1} CONFIG.PCW_GPIO_EMIO_GPIO_IO {8}] $ps
 make_bd_intf_pins_external [get_bd_intf_pins ps7/FIXED_IO]
 set out [create_bd_port -dir O -from 7 -to 0 ps_keys]
 connect_bd_net [get_bd_pins ps7/GPIO_O] $out
 set zero [create_bd_cell -type ip -vlnv xilinx.com:ip:xlconstant:1.1 zero]
 set_property -dict [list CONFIG.CONST_WIDTH {8} CONFIG.CONST_VAL {0}] $zero
 connect_bd_net [get_bd_pins zero/dout] [get_bd_pins ps7/GPIO_I]
 validate_bd_design
 save_bd_design
}
set bd [get_files */uart_ps.bd]
open_bd_design $bd
source $base/usb_host_control/board_ddr.tcl
# Enable USB0 ULPI, its board reset GPIO, DDR, and correct bank voltage.
set_property -dict [list CONFIG.PCW_EN_DDR {1} CONFIG.PCW_UIPARAM_DDR_ENABLE {1} CONFIG.PCW_USB0_PERIPHERAL_ENABLE {1} CONFIG.PCW_USB0_USB0_IO {MIO 28 .. 39} CONFIG.PCW_GPIO_MIO_GPIO_ENABLE {1} CONFIG.PCW_GPIO_MIO_GPIO_IO {MIO} CONFIG.PCW_USB_RESET_ENABLE {1} CONFIG.PCW_USB_RESET_SELECT {Share reset pin} CONFIG.PCW_USB0_RESET_ENABLE {1} CONFIG.PCW_USB0_RESET_IO {MIO 46} CONFIG.PCW_USB_RESET_POLARITY {Active Low} CONFIG.PCW_MIO_46_IOTYPE {LVCMOS 1.8V} CONFIG.PCW_PRESET_BANK1_VOLTAGE {LVCMOS 1.8V}] [get_bd_cells ps7]
if {[llength [get_bd_intf_ports -quiet DDR]] == 0} {
 if {[llength [get_bd_intf_ports -quiet DDR_0]] == 0} {make_bd_intf_pins_external [get_bd_intf_pins ps7/DDR]}
 set_property name DDR [get_bd_intf_ports DDR_0]
}
validate_bd_design
puts "USB reset selection: [get_property CONFIG.PCW_USB0_RESET_IO [get_bd_cells ps7]]"
if {[get_property CONFIG.PCW_USB_RESET_ENABLE [get_bd_cells ps7]] ne "1"} {error "USB PHY reset not enabled"}
if {[get_property CONFIG.PCW_USB0_RESET_IO [get_bd_cells ps7]] ne "MIO 46"} {error "USB PHY reset must use MIO46"}
save_bd_design
generate_target all $bd
make_wrapper -files $bd -top
add_files -norecurse [glob $base/FPGA_project.srcs/sources_1/bd/uart_ps/hdl/uart_ps_wrapper.v]

generate_target all [get_ips {rgb2dvi_0 video_clock}]
set_property GENERATE_SYNTH_CHECKPOINT false $bd
set_property top design_file [get_filesets sources_1]
add_files -norecurse [glob $base/FPGA_project.srcs/sources_1/new/*.v]
update_compile_order -fileset sources_1
# Load the Vivado 2019.1 XPM memory primitives used by the card-1 BRAM banks.
set xpm_memory_source [file join $::env(XILINX_VIVADO) data ip xpm xpm_memory hdl xpm_memory.sv]
if {![file exists $xpm_memory_source]} {error "XPM memory source not found: $xpm_memory_source"}
read_verilog -sv -library xpm $xpm_memory_source
# Direct build avoids Windows Script Host dependencies in launch_runs.
set_property generate_synth_checkpoint false [get_files {*/rgb2dvi_0/rgb2dvi_0.xci */video_clock/video_clock.xci}]
# MMCM already derives both clocks from the 50 MHz reference.
# Vendor SerialClk constraint incorrectly derives one sibling MMCM output
# from another; retain the MMCM's automatic clock derivation instead.
set_property USED_IN_SYNTHESIS false [get_files *rgb2dvi_clocks.xdc]
set_property USED_IN_IMPLEMENTATION false [get_files *rgb2dvi_clocks.xdc]
synth_design -top design_file -part xc7z020clg400-2
opt_design -retarget -propconst -sweep
place_design
phys_opt_design
route_design
report_timing_summary -max_paths 12 -file $base/usb_timing_summary.txt
report_timing -delay_type max -slack_lesser_than 0.0 -max_paths 100 -nworst 1 -file $base/usb_setup_violations.txt
report_drc -file $base/usb_drc.txt
report_utilization -file $base/usb_utilization.txt
if {[get_property SLACK [get_timing_paths -delay_type max -max_paths 1]] < 0} {error "Setup timing not met; bitstream not released"}
if {[get_property SLACK [get_timing_paths -delay_type min -max_paths 1]] < 0} {error "Hold timing not met; bitstream not released"}
write_checkpoint -force $base/usb_routed.dcp
write_bitstream -force $base/touhou_usb_keyboard.bit
write_hwdef -force -file $base/usb_host_control/usb.hwdef
write_sysdef -force -hwdef $base/usb_host_control/usb.hwdef -bitfile $base/touhou_usb_keyboard.bit -file $base/usb_host_control/usb.hdf
file copy -force $base/FPGA_project.srcs/sources_1/bd/uart_ps/ip/uart_ps_ps7_0/ps7_init.tcl $base/usb_host_control/ps7_init.tcl
close_project
