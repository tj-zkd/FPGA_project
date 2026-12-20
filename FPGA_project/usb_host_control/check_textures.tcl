# Run after the normal JTAG loader. Compare DDR against the packed file
# without stopping either ARM core.
set dir [file dirname [file normalize [info script]]]
set fd [open $dir/junko_textures.bin rb]
set packed [read $fd]
close $fd
connect
targets -set -filter {name =~ "APU*"}
set checks 0
foreach {offset stride height width} {0 1024 74 280 131072 256 92 112 196608 256 256 128} {
 foreach row [list 0 1 [expr {$height/3}] [expr {$height/2}] [expr {$height-2}] [expr {$height-1}]] {
  foreach col [list 0 [expr {$width/4}] [expr {$width/2-1}]] {
   set index [expr {$offset+$row*$stride+4*$col}]
   binary scan $packed @${index}i sample
   set address [expr {0x1ff00000+$index}]
   set actual [mrd -address-space AP0 -value $address]
   if {$actual != ($sample & 0xffffffff)} {error [format "DDR mismatch at %08X: got %08X expected %08X" $address $actual $sample]}
   incr checks
  }
 }
}
disconnect
puts "PASS: $checks texture samples match DDR"
