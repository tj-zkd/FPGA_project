`timescale 1ns/1ps
module video_clock(input clk_in1,reset,output reg clk_out1=0,output clk_out2,output locked);
 always #5 clk_out1=~clk_out1;
 assign clk_out2=clk_out1;
 assign locked=1'b1;
endmodule
module rgb2dvi_0(input [23:0] vid_pData,input vid_pVDE,vid_pHSync,vid_pVSync,PixelClk,SerialClk,aRst_n,output TMDS_Clk_p,TMDS_Clk_n,output [2:0] TMDS_Data_p,TMDS_Data_n,output oen);
endmodule
module tb;
 reg clk=0;
 design_file dut(.sys_clk(clk));
 integer n, active=0, hsync=0, vsync=0;
 reg [7:0] start_phase;
 initial begin
  repeat(5) @(negedge dut.pclk);
  wait(dut.x==0 && dut.y==0);
  @(negedge dut.pclk);
  start_phase=dut.phase;
  for(n=0;n<2475000;n=n+1) begin
   if(dut.de) active=active+1;
   if(dut.hs) hsync=hsync+1;
   if(dut.vs) vsync=vsync+1;
   @(negedge dut.pclk);
  end
  if(active!=2073600 || hsync!=49500 || vsync!=11000 || dut.x!=0 || dut.y!=0 || dut.phase!=(start_phase+8'd1)) begin
    $display("FAIL active=%d hs=%d vs=%d phase=%d",active,hsync,vsync,dut.phase); $fatal;
  end
  $display("PASS: frame dimensions, active pixels, sync widths, animation");
  $finish;
 end
endmodule
