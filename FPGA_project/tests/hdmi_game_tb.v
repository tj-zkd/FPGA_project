`timescale 1ns/1ps
module video_clock(input clk_in1,reset,output reg clk_out1=0,output clk_out2,output reg clk_out3=0,output locked);
 always #5 clk_out1=~clk_out1;
 initial begin #5; forever begin clk_out3=1;#10;clk_out3=0;#10;end end
 assign clk_out2=clk_out1; assign locked=1'b1;
endmodule
module rgb2dvi_0(input [23:0] vid_pData,input vid_pVDE,vid_pHSync,vid_pVSync,PixelClk,SerialClk,aRst_n,output TMDS_Clk_p,TMDS_Clk_n,output [2:0] TMDS_Data_p,TMDS_Data_n,output oen);
endmodule
module hdmi_game_tb;
 reg sys=0;reg [3:0] keys=15;
 design_file dut(.sys_clk(sys),.key_n(keys));
 integer n,active=0,nonblack=0;
 initial begin
 repeat(10) @(negedge dut.pclk);
 wait(dut.x==0 && dut.y==0);@(negedge dut.pclk);
 for(n=0;n<2475000;n=n+1) begin
  if(dut.de_d[7]) begin
   active=active+1;
   if((^dut.rgb)===1'bx) $fatal(1,"unknown video pixel");
   if(dut.rgb!=0) nonblack=nonblack+1;
  end
  @(negedge dut.pclk);
 end
 if(active!=2073600 || nonblack==0) $fatal(1,"invalid HDMI active raster");
 keys=4'b0011;repeat(371270) @(negedge dut.pclk);
 if(dut.game.game_state!=0) $fatal(1,"debounced start chord");
 keys=15;repeat(371270) @(negedge dut.pclk);
 keys=4'b0011;repeat(371270) @(negedge dut.pclk);
 if(!dut.game.r_pause) $fatal(1,"debounced pause chord");
 $display("PASS: full HDMI raster, known RGB, dual clock renderer, board key start/pause");$finish;
 end
 initial begin #100000000;$fatal(1,"timeout");end
endmodule
