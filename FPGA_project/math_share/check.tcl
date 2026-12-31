open_checkpoint math_share/out/usb_routed.dcp
check_timing -verbose -file math_share/out/constraints.txt
report_route_status -file math_share/out/routes.txt
foreach {name objects} {circle {game/common_circle game/u_gpu_ebul game/u_card7 game/u_card1} motion {game/u_boss1_motion game/trig_service} seed {game/u_card2/seed_circle game/u_card2/g_emitters*.u_seed}} {
 if {[catch {
   show_schematic -name $name [get_cells $objects]
   after 1000
   write_schematic -name $name -force -format svg math_share/$name.svg
 } err]} {puts "diagram error $err"}
}
exit
