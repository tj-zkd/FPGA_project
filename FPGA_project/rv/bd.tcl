if {![llength [get_bd_cells -quiet rv_mem]]} {
 set_property CONFIG.PCW_USE_M_AXI_GP0 1 [get_bd_cells ps7]
 set b [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_bram_ctrl:4.1 rv_mem]
 set_property -dict {CONFIG.SINGLE_PORT_BRAM 1 CONFIG.DATA_WIDTH 32 CONFIG.PROTOCOL AXI4LITE} $b
 set a [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_protocol_converter:2.1 rv_axi]
 set_property -dict {CONFIG.SI_PROTOCOL AXI3 CONFIG.MI_PROTOCOL AXI4LITE} $a
 connect_bd_intf_net [get_bd_intf_pins ps7/M_AXI_GP0] [get_bd_intf_pins rv_axi/S_AXI]
 connect_bd_intf_net [get_bd_intf_pins rv_axi/M_AXI] [get_bd_intf_pins rv_mem/S_AXI]
 connect_bd_net [get_bd_pins clocks/clk_out1] [get_bd_pins ps7/M_AXI_GP0_ACLK] [get_bd_pins rv_axi/aclk] [get_bd_pins rv_mem/s_axi_aclk]
 connect_bd_net [get_bd_pins rst/peripheral_aresetn] [get_bd_pins rv_axi/aresetn] [get_bd_pins rv_mem/s_axi_aresetn]
 make_bd_intf_pins_external [get_bd_intf_pins rv_mem/BRAM_PORTA]
 set_property name loader [get_bd_intf_ports BRAM_PORTA_0]
 set_property CONFIG.READ_WRITE_MODE READ_WRITE [get_bd_intf_ports loader]
 assign_bd_address -offset 0x42000000 -range 64K [get_bd_addr_segs rv_mem/S_AXI/Mem0]
}

