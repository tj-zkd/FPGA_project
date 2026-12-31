@echo off
set B=D:\Xilinx\Vivado\2019.1\bin
set V=FPGA_project.srcs\sources_1\new
call %B%\xvlog.bat %V%\boss1_motion.v %V%\steering_cordic.v math_share\motion_ref.v || exit /b 1
call %B%\xvlog.bat -sv math_share\motion.sv || exit /b 1
call %B%\xelab.bat -timescale 1ns/1ps motion_test -s mtest || exit /b 1
call %B%\xsim.bat mtest -runall
