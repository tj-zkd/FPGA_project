# JTAG-only volatile loading. No SD card, flash programming or PC key relay.
proc start_usb_keyboard {} {
 set base [file dirname [file normalize [info script]]]
 foreach name {ps7_init.tcl zImage system.dtb keyboard_initramfs.cpio.gz boot_linux.elf boot_addresses.tcl} {
  if {![file exists $base/$name]} {error "Missing boot asset: $name"}
 }
 if {![file exists $base/../touhou_usb_keyboard.bit]} {error "Missing USB game bitstream"}
 source $base/boot_addresses.tcl
 connect
 set matches [targets -target-properties -filter {name =~ "APU*"}]
 if {[llength $matches] != 1} {error "Connect exactly one Zynq board via JTAG"}
 targets -set -filter {name =~ "APU*"}
 rst -system
 after 1000
 targets -set -filter {name =~ "ARM*#0"}
 if {[catch {stop} stop_message stop_options]} {
  if {![regexp -nocase {^already stopped\.?$} [string trim $stop_message]]} {
   return -options $stop_options $stop_message
  }
  puts "ARM is already stopped; continuing initialization."
 }
 # Generated initialization procedures refer to namespace-global variables.
 uplevel #0 [list source $base/ps7_init.tcl]
 puts "Initializing board DDR and USB PHY..."
 ps7_init
 # Expose DDR at physical zero for ARM Linux; move all OCM banks high.
 mwr 0xF8000008 0xDF0D
 mask_write 0xF8000910 0x0000000F 0x0000000F
 mwr 0xF8000004 0x767B
 # ARM Linux decompresses at DDR 0x8000: include low DDR in SCU filtering.
 mwr 0xF8F00040 0x00000000
 # Check DDR before loading a large Linux image.
 mwr 0x1F000000 0xA55AA55A
 if {[mrd -value 0x1F000000] != 0xA55AA55A} {error "DDR check failed"}
 mwr 0x1F000000 0
 fpga -file $base/../touhou_usb_keyboard.bit
 targets -set -filter {name =~ "ARM*#0"}
 ps7_post_config
 puts "Loading Linux and keyboard service (approximately 19 MB)..."
 dow -data $base/zImage $kernel_addr
 dow -data $base/system.dtb $dtb_addr
 dow -data $base/keyboard_initramfs.cpio.gz $initrd_addr
 dow $base/boot_linux.elf
 rwr cpsr 0xD3
 con
 puts "Linux boot started. Wait for enumeration, then use the keyboard in J3 HOST."
 puts "J5 and J6 must both be fitted. Enter/P starts; WASD/arrows move."
 disconnect
 # Some XSCT Windows wrappers do not propagate Tcl exit codes reliably.
 # Emit a per-invocation success marker only after the complete load sequence.
 if {[info exists ::argv] && [llength $::argv] == 1} {
  set marker [open [lindex $::argv 0] w]
  puts $marker "JTAG_LOAD_COMPLETE"
  close $marker
 }
}
if {[catch {start_usb_keyboard} message]} {
 puts stderr "USB KEYBOARD START FAILED: $message"
 exit 1
}
