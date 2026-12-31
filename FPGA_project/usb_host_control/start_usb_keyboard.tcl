# JTAG-only volatile loading. No SD card, flash programming or PC key relay.
proc start_usb_keyboard {} {
 set base [file dirname [file normalize [info script]]]
 foreach name {ps7_init.tcl junko_textures.bin zImage junko.dtb keyboard_initramfs.cpio.gz boot_linux.elf boot_addresses.tcl} {
  if {![file exists $base/$name]} {error "Missing boot asset: $name"}
 }
 if {[file size $base/junko_sfx.bin]!=131072} {error "Invalid SFX payload"}
 set music [file normalize $base/../../audio_tools/music.bin]
 if {[file exists $music]} {
  set f [open $music rb]
  set ok [binary scan [read $f 4] i count]
  close $f
  if {!$ok || $count<1 || $count>=643072 || [file size $music]!=128*($count+1)} {error "Invalid PCM length"}
 }
 set ps_only [expr {[info exists ::argv] && $::argv eq "--ps-only"}]
 if {!$ps_only && ![file exists $base/../junko_usb_bd.bit]} {error "Missing USB game bitstream"}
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
 if {[file exists $music]} {
  puts "Loading local stereo PCM ($count blocks)"
  dow -data $music 0x1B000000
 } else {
  mwr 0x1B000000 0
  puts "No local music file, playing sound effects only"
 }
 dow -data $base/junko_sfx.bin 0x1FEE0000
 dow -data $base/junko_textures.bin 0x1FF00000
 if {!$ps_only} {
 puts "Loading Junko BD: [file normalize $base/../junko_usb_bd.bit]"
 fpga -file $base/../junko_usb_bd.bit
 }
 targets -set -filter {name =~ "ARM*#0"}
 ps7_post_config
 puts "Loading Linux and keyboard service (approximately 19 MB)..."
 dow -data $base/zImage $kernel_addr
 dow -data $base/junko.dtb $dtb_addr
 dow -data $base/keyboard_initramfs.cpio.gz $initrd_addr
 dow $base/boot_linux.elf
 rwr cpsr 0xD3
 con
 puts "Linux boot started. Wait for enumeration, then use the keyboard in J3 HOST."
 puts "J5 and J6 must both be fitted. Enter/P starts; WASD/arrows move."
 disconnect
 # Some XSCT Windows wrappers do not propagate Tcl exit codes reliably.
 # Emit a per-invocation success marker only after the complete load sequence.
 if {!$ps_only && [info exists ::argv] && [llength $::argv] == 1} {
  set marker [open [lindex $::argv 0] w]
  puts $marker "JTAG_LOAD_COMPLETE"
  close $marker
 }
}
if {[catch {start_usb_keyboard} message]} {
 puts stderr "USB KEYBOARD START FAILED: $message"
 exit 1
}


