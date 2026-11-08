`timescale 1ns/1ps
// Replaces CORDIC with quantized sin/cos; Q3.13 radians -> Q2.14.
module angle_lut(input aclk,input s_axis_phase_tvalid,input [15:0] s_axis_phase_tdata,output reg [31:0] m_axis_dout_tdata);
 (* rom_style="block" *) reg [31:0] lut[0:1023];
 initial $readmemh("E:/FPGA/FPGA_project/FPGA_project/game_assets/angle.mem",lut);
 always @(posedge aclk) if(s_axis_phase_tvalid) m_axis_dout_tdata<=lut[s_axis_phase_tdata[15:6]];
endmodule
