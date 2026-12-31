# Vivado GUI runs synthesis from .runs/synth_1, while batch builds use the project root.
set asset_root [file dirname [file normalize [info script]]]
set stage [file normalize [file join [pwd] game_assets]]
set source_dir [file join $asset_root game_assets]
file mkdir $stage
foreach {rom count} {rice 8192 fairy 16384 trig_phase 1329 trig_trim 5425 background_rom 65536 boss_rom 20720 card1_trace 2048 card2_seed_rom 4096 player_rom 10304 ui_rom 32768} {
 set path [file join $source_dir $rom.mem]
 set fd [open $path r]
 set words [split [string trim [read $fd]] "\n"]
 close $fd
 if {[llength $words] != $count} {error "Wrong ROM length: $path"}
 foreach w $words {if {![regexp {^[a-fA-F0-9]+$} $w]} {error "Invalid ROM data: $path"}}
 if {![string equal -nocase $source_dir $stage]} {file copy -force $path $stage}
 puts "JUNKO_ROM $rom $count"
}
file mkdir [file join [pwd] rv]
set fw [file join $asset_root rv rules.mem]
if {[file normalize $fw] ne [file normalize rv/rules.mem]} {file copy -force $fw rv/rules.mem}
set_msg_config -id {Synth 8-4445} -new_severity ERROR
