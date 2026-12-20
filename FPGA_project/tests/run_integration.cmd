@echo off
setlocal
set "PATH=D:\Xilinx\Vivado\2019.1\bin;%PATH%"
cd /d "%~dp0"
if not exist game_assets mkdir game_assets
copy /Y ..\game_assets\*.mem game_assets\ >nul
set "src=..\FPGA_project.srcs\sources_1"
set "bd=%src%\bd\uart_ps\ip"
call xvhdl "%bd%\uart_ps_trig_0\sim\uart_ps_trig_0.vhd" "%bd%\uart_ps_mac_x_0\sim\uart_ps_mac_x_0.vhd" "%bd%\uart_ps_mac_y_0\sim\uart_ps_mac_y_0.vhd" || exit /b 1
call xvlog "%src%\new\angle_lut.v" "%src%\new\boss_card1_engine.v" "%src%\new\boss_card2_boundary.v" "%src%\new\boss_card2_engine.v" "%src%\new\boss_card2_scheduler.v" "%src%\new\boss_card7_engine.v" "%src%\new\boss1_motion.v" "%src%\new\curve_laser_motion.v" "%src%\new\curve_laser_params.v" "%src%\new\curve_laser_render.v" "%src%\new\curve_laser_shared_render.v" "%src%\new\curve_laser_unit.v" "%src%\new\design_file.v" "%src%\new\game_roms.v" "%src%\new\gpu_bullet_manager.v" "%src%\new\junko_lines.v" "%src%\new\player_bullet_collision.v" "%src%\new\ps_keyboard.v" "%src%\new\steering_cordic.v" "%src%\new\touhou_core.v" card7_integration_tb.v || exit /b 1
call xelab -L xpm -L cordic_v6_0_15 -L xbip_dsp48_macro_v3_0_17 card7_integration_tb -s spell_system || exit /b 1
call xsim spell_system -runall

