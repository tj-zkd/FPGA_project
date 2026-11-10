if {[catch {connect -url tcp:127.0.0.1:3121} message]} {puts "NO_HW_SERVER: $message";exit 0}
puts [targets]
disconnect
