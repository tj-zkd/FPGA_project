@echo off
set B=D:\Xilinx\Vivado\2019.1\bin
set V=FPGA_project.srcs\sources_1\new
call %B%\xvlog.bat %V%\VexRiscv_Min.v %V%\rv_rules.v %V%\player_bullet_collision.v %V%\gpu_bullet_manager.v rv\old.v || exit /b 1
call %B%\xvlog.bat -sv rv\pair.sv || exit /b 1
call %B%\xelab.bat -timescale 1ns/1ps pair_tb -s pair_check || exit /b 1
call %B%\xsim.bat pair_check -runall
