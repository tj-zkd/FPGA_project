@echo off
setlocal
set "PATH=D:\Xilinx\Vivado\2019.1\bin;%PATH%"
cd /d "%~dp0"
call xvlog "..\FPGA_project.srcs\sources_1\new\curve_laser_shared_render.v" curve_dense_tb.v || exit /b 1
call xelab curve_dense_tb -s curve_dense_test || exit /b 1
call xsim curve_dense_test -runall

