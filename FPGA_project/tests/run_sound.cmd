@echo off
setlocal
set "PATH=D:\Xilinx\Vivado\2019.1\bin;%PATH%"
cd /d "%~dp0"
if not exist sound_sim mkdir sound_sim
cd sound_sim
call xvlog -sv ..\..\FPGA_project.srcs\sources_1\new\junko_sound.v ..\sound_tb.sv || exit /b 1
call xelab sound_tb -s sound_test || exit /b 1
call xsim sound_test -runall
