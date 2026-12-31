`timescale 1ns/1ps
// One synchronous read port for each concurrent trajectory.
// No independent trigonometric ROM: all writes originate in the BD core.
module angle_lut(input aclk,input trig_wr,input [12:0] trig_addr,input [31:0] trig_value,
 input s_axis_phase_tvalid,input [15:0] s_axis_phase_tdata,output reg [31:0] m_axis_dout_tdata);
 (* ram_style="block" *) reg [31:0] lut[0:1023];
 always @(posedge aclk)begin
  if(trig_wr && trig_addr[12:10]==3'b100)lut[trig_addr[9:0]]<=trig_value;
  if(s_axis_phase_tvalid)m_axis_dout_tdata<=lut[s_axis_phase_tdata[15:6]];
 end
endmodule
