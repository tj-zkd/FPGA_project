proc start_keyboard {} {
# Run with xsct. Downloads only volatile FPGA/OCM contents; no flash writes.
set base [file dirname [file normalize [info script]]]
set init $base/ps7_init.tcl
foreach f [list $init $base/keyboard.elf $base/../touhou_uart.bit] {
 if {![file exists $f]} {error "Missing build output: $f"}
}
connect
# Require exactly one physical target rather than selecting an arbitrary board.
set matches [targets -target-properties -filter {name =~ "APU*"}]
if {[llength $matches] != 1} {error "Connect exactly one Zynq board; found [llength $matches] APU targets"}
targets -set -filter {name =~ "APU*"}
rst -system
after 1000
targets -set -filter {name =~ "ARM*#0"}
stop
source $init
ps7_init
fpga -file $base/../touhou_uart.bit
ps7_post_config
dow $base/keyboard.elf
con
puts "Keyboard firmware running. Open pc_control/keyboard_uart.py and connect to the CP2102 COM port."
disconnect

}
if {[catch {start_keyboard} message]} {
 puts stderr "START FAILED: $message"
 exit 1
}
