# Sample the PCM allocation through the debug port without halting Linux.
set base [file dirname [file normalize [info script]]]
set music [file normalize $base/../../audio_tools/music.bin]
set f [open $music rb]
set size [file size $music]
connect
targets -set -filter {name =~ "APU*"}
set checks 0
for {set k 0} {$k<=64} {incr k} {
 set offset [expr {4*(($size/4-1)*$k/64)}]
 seek $f $offset
 binary scan [read $f 4] i expected
 set address [expr {0x1b000000+$offset}]
 set sample [mrd -address-space AP0 -value $address]
 if {$sample != ($expected & 0xffffffff)} {error [format "Music mismatch at %08X" $address]}
 incr checks
}
close $f
disconnect
puts "PASS: $checks music samples match DDR"
