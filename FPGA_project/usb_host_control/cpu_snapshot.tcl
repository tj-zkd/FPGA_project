connect
targets -set -filter {name =~ "ARM*#0"}
if {[catch {stop} msg]} {puts $msg}
puts [rrd pc]
puts [rrd cpsr]
puts [rrd r0]
puts [rrd r1]
puts [rrd r2]
foreach a {0xF8000910 0xF8F00040 0xF8F00044 0xE0001000 0xE0001004 0xE000102C 0xE000A048} {catch {puts [mrd $a]}}
con
disconnect
