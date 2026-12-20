@echo off
setlocal
set "PATH=D:\Xilinx\Vivado\2019.1\bin;%PATH%"
cd /d "%~dp0"
call xvlog -sv "..\vendor_ip\junko_pcm\hdl\audio_clock_regeneration_packet.sv" "..\vendor_ip\junko_pcm\hdl\audio_info_frame.sv" "..\vendor_ip\junko_pcm\hdl\audio_sample_packet.sv" "..\vendor_ip\junko_pcm\hdl\auxiliary_video_information_info_frame.sv" "..\vendor_ip\junko_pcm\hdl\hdmi.sv" "..\vendor_ip\junko_pcm\hdl\junko_av.sv" "..\vendor_ip\junko_pcm\hdl\packet_assembler.sv" "..\vendor_ip\junko_pcm\hdl\packet_picker.sv" "..\vendor_ip\junko_pcm\hdl\serializer.sv" "..\vendor_ip\junko_pcm\hdl\source_product_description_info_frame.sv" "..\vendor_ip\junko_pcm\hdl\tmds_channel.sv" hdmi_tb.sv
call xvlog D:\Xilinx\Vivado\2019.1\data\verilog\src\glbl.v
call xelab -timescale 1ns/1ps -L unisims_ver -L secureip -L unimacro_ver hdmi_tb glbl -s av_test
call xsim av_test -runall


