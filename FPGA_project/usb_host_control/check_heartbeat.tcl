connect
targets -set -filter {name =~ "APU*"}
foreach a {0xE000A284 0xE000A288 0xE0002140 0xE0002184 0xE00021A8} {puts [mrd -address-space AP0 $a]}
set samples {}
for {set i 0} {$i<80} {incr i} {
 lappend samples [mrd -address-space AP0 -value 0xE000A048]
 after 13
}
puts [lsort -unique $samples]
disconnect
