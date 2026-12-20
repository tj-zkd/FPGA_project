set_property PACKAGE_PIN U18 [get_ports {sys_clk}]
set_property IOSTANDARD LVCMOS33 [get_ports {sys_clk}]
create_clock -period 20.000 -waveform {0.000 10.000} [get_ports sys_clk]
set_property IOSTANDARD TMDS_33 [get_ports TMDS_clk_n]
set_property PACKAGE_PIN N18 [get_ports TMDS_clk_p]
set_property IOSTANDARD TMDS_33 [get_ports TMDS_clk_p]
set_property IOSTANDARD TMDS_33 [get_ports {TMDS_data_n[0]}]
set_property PACKAGE_PIN V20 [get_ports {TMDS_data_p[0]}]
set_property IOSTANDARD TMDS_33 [get_ports {TMDS_data_p[0]}]
set_property IOSTANDARD TMDS_33 [get_ports {TMDS_data_n[1]}]
set_property PACKAGE_PIN T20 [get_ports {TMDS_data_p[1]}]
set_property IOSTANDARD TMDS_33 [get_ports {TMDS_data_p[1]}]
set_property IOSTANDARD TMDS_33 [get_ports {TMDS_data_n[2]}]
set_property PACKAGE_PIN N20 [get_ports {TMDS_data_p[2]}]
set_property IOSTANDARD TMDS_33 [get_ports {TMDS_data_p[2]}]
set_property PACKAGE_PIN V16 [get_ports hdmi_oen]
set_property IOSTANDARD LVCMOS33 [get_ports hdmi_oen]

# AX7020 user manual section 7.7: KEY1..KEY4, active low.
set_property PACKAGE_PIN N15 [get_ports {key_n[0]}]
set_property PACKAGE_PIN N16 [get_ports {key_n[1]}]
set_property PACKAGE_PIN T17 [get_ports {key_n[2]}]
set_property PACKAGE_PIN R17 [get_ports {key_n[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {key_n[*]}]
set_false_path -from [get_ports {key_n[*]}] -to [get_cells -hier -filter {NAME =~ *key_meta_reg*}]

# PS GPIO is asynchronous to game_clk. Only the first capture stage is excepted.
# Heartbeat and mask pass two stages; mask is captured one cycle later.
set_false_path -to [get_pins -hier -filter {NAME =~ *keyboard/meta_reg*/D}]

