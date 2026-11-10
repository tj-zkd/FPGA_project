connect
targets -set -filter {name =~ "APU*"}
foreach a {0xE000A048 0xE0002140 0xE0002184 0xE00021A8 0xF80007B8} {catch {puts [mrd -address-space AP0 $a]}}
disconnect
