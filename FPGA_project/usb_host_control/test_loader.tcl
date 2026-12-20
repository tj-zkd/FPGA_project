# Exercise the loader without contacting a physical board.
set actions {}
foreach cmd {connect disconnect targets rst stop mwr mrd fpga dow con rwr mask_write} {
 if {[llength [info commands $cmd]]} {rename $cmd original_$cmd}
}
proc connect args {lappend ::actions connect}
proc disconnect args {lappend ::actions disconnect}
proc targets args {if {[lsearch $args -target-properties]>=0} {return [list [dict create target_id 1 name APU]]};return ""}
proc rst args {lappend ::actions reset}
proc stop args {
 if {[info exists ::env(USB_TEST_STOP_ERROR)]} {error $::env(USB_TEST_STOP_ERROR)}
 error "Already stopped"
}
proc mwr args {if {[lindex $args 0] eq "0xF8F00040"} {if {[lindex $args 1] ne "0x00000000"} {error "wrong SCU low DDR mapping"};lappend ::actions low_ddr}}
proc mrd args {return 0xA55AA55A}
proc mask_write args {if {[lindex $args 0] eq "0xF8000910"} {lappend ::actions remap}}
proc fpga args {
 if {[file tail [lindex $args end]] ne "junko_usb_bd.bit"} {error "Wrong bitstream: $args"}
 lappend ::actions bit
}
proc dow args {lappend ::actions [file tail [lindex $args [expr {[lindex $args 0] eq "-data" ? 1 : 0}]]]}
proc rwr args {if {$args ne "cpsr 0xD3"} {error "wrong ARM entry mode"};lappend ::actions arm_mode}
proc con args {lappend ::actions run}
rename source original_source
proc source {path} {
 if {[file tail $path] eq "ps7_init.tcl"} {
  # Load the REAL generated file in the caller's scope: a local source would
  # fail these assertions, reproducing the board failure without hardware.
  uplevel 1 [list original_source $path]
  foreach var {PCW_SILICON_VER_1_0 PCW_SILICON_VER_2_0 PCW_SILICON_VER_3_0 APU_FREQ} {
   if {![info exists ::$var]} {error "Generated PS global missing: $var"}
  }
  rename ::ps7_init ::generated_ps7_init
  rename ::ps7_post_config ::generated_ps7_post_config
  proc ::ps_version {} {return 0x2}
  proc ::mask_poll args {}
  proc ::mask_delay args {}
  proc ::ps7_init {} {generated_ps7_init; lappend ::actions ps_init}
  proc ::ps7_post_config {} {generated_ps7_post_config; lappend ::actions post_config}
  return
 }
 uplevel 1 [list original_source $path]
}
set base [file dirname [file normalize [info script]]]
source $base/start_usb_keyboard.tcl
set expected {connect reset ps_init remap low_ddr junko_textures.bin bit post_config zImage junko.dtb keyboard_initramfs.cpio.gz boot_linux.elf arm_mode run disconnect}
if {[file exists $base/../../audio_tools/music.bin]} {set expected [linsert $expected 5 music.bin]}
if {$actions ne $expected} {error "Unexpected load order: $actions"}
puts "PASS: real generated PS initialization/global scope, loader sequence, DDR check and ARM entry (mock hardware)"

