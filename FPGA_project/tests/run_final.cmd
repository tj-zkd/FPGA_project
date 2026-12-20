@echo off
setlocal
set "PATH=D:\Xilinx\Vivado\2019.1\bin;%PATH%"
cd /d "%~dp0"
set "src=..\FPGA_project.srcs\sources_1"
set "bd=%src%\bd\uart_ps\ip"
call xvhdl "%bd%\uart_ps_trig_0\sim\uart_ps_trig_0.vhd" "%bd%\uart_ps_mac_x_0\sim\uart_ps_mac_x_0.vhd" "%bd%\uart_ps_mac_y_0\sim\uart_ps_mac_y_0.vhd" || exit /b 1
call xvlog "%src%\new\player_bullet_collision.v" "%src%\new\boss_card7_engine.v" card7_engine_tb.v || exit /b 1
call xelab -L cordic_v6_0_15 -L xbip_dsp48_macro_v3_0_17 card7_engine_tb -s final_test || exit /b 1
call xsim final_test -runall
