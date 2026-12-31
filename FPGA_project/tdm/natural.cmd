@echo off
set B=D:\Xilinx\Vivado\2019.1\bin
set V=FPGA_project.srcs\sources_1\new
call %B%\xvlog.bat %V%\angle_lut.v %V%\game_roms.v %V%\player_bullet_collision.v %V%\boss_card2_scheduler.v %V%\boss_card2_boundary.v %V%\curve_laser_motion.v %V%\curve_laser_shared_render.v %V%\boss_card2_engine.v tdm\old_render.v tdm\old.v || exit /b 1
call %B%\xvlog.bat -sv tdm\natural.sv || exit /b 1
call %B%\xelab.bat -timescale 1ns/1ps natural_test -s natural_compare || exit /b 1
call %B%\xsim.bat natural_compare -runall
