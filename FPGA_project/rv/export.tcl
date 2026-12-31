open_project -read_only FPGA_project.xpr
open_bd_design FPGA_project.srcs/sources_1/bd/uart_ps/uart_ps.bd
after 2000
if {[catch {write_bd_layout -force -format svg rv/block.svg} e]} {puts $e}
exit


