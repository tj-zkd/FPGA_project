# Read-only snapshot. Never resets, stops, or reprograms the board.
if {[catch {
 connect -url tcp:127.0.0.1:3121
 targets -set -filter {name =~ "ARM*#0"}
 foreach addr {0xE000A048 0xE000A284 0xE000A288 0xE0002140 0xE0002184 0xE00021A8} {
  if {[catch {mrd $addr} value]} {puts "$addr UNREADABLE: $value"} else {puts $value}
 }
 disconnect
} message]} {puts "READ_ONLY_DIAGNOSTIC_UNAVAILABLE: $message"}
