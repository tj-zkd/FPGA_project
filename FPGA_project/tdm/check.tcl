open_checkpoint tdm/out/usb_routed.dcp
check_timing -verbose -file tdm/out/constraints.txt
report_route_status -file tdm/out/routes.txt
set top game/u_card2/curves
set units [get_cells -hier -filter {REF_NAME =~ curve_laser_motion*}]
puts "OLD_UNITS [llength $units]"
puts "TDM [get_cells $top]"
puts "MULTIPLIERS [get_cells -hier -filter {NAME =~ game/u_card2/curves/* && REF_NAME == DSP48E1}]"
if {[catch {
 show_schematic -name shared [get_cells {game/u_card2/curves game/u_card2/u_render}]
 after 1000
 write_schematic -name shared -force -format svg tdm/shared.svg
 write_schematic -name shared -force -format pdf tdm/shared.pdf
} e]} {puts "SCHEMATIC: $e"}
exit
