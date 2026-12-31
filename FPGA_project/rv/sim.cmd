@echo off
set B=D:\Xilinx\Vivado\2019.1\bin
set V=FPGA_project.srcs\sources_1\new
call %B%\xvlog.bat %V%\VexRiscv_Min.v %V%\rv_rules.v || exit /b 1
call %B%\xvlog.bat -sv rv\tb.sv || exit /b 1
call %B%\xelab.bat -timescale 1ns/1ps rules_tb -s rv_check || exit /b 1
call %B%\xsim.bat rv_check -runall

