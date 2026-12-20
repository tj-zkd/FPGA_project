@echo off
setlocal
set "PATH=D:\Xilinx\Vivado\2019.1\bin;%PATH%"
cd /d "%~dp0"
call xvlog "..\FPGA_project.srcs\sources_1\new\junko_lines.v" junko_lines_tb.v || exit /b 1
call xelab junko_lines_tb -s lines_test || exit /b 1
call xsim lines_test -runall
