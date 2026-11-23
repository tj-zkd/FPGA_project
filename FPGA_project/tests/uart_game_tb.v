`timescale 1ns/1ps
module video_clock(input clk_in1,reset,output reg clk_out1=0,output clk_out2,output reg clk_out3=0,output locked);
 always #5 clk_out1=~clk_out1;
 initial begin #5; forever begin clk_out3=1;#10;clk_out3=0;#10;end end
 assign clk_out2=clk_out1; assign locked=1'b1;
endmodule
module rgb2dvi_0(input [23:0] vid_pData,input vid_pVDE,vid_pHSync,vid_pVSync,PixelClk,SerialClk,aRst_n,output TMDS_Clk_p,TMDS_Clk_n,output [2:0] TMDS_Data_p,TMDS_Data_n,output oen);
endmodule
module uart_ps_wrapper(inout [53:0] FIXED_IO_0_mio,inout FIXED_IO_0_ps_clk,FIXED_IO_0_ps_porb,FIXED_IO_0_ps_srstb,FIXED_IO_0_ddr_vrn,FIXED_IO_0_ddr_vrp,inout [14:0] DDR_addr,inout [2:0] DDR_ba,inout DDR_cas_n,DDR_ck_n,DDR_ck_p,DDR_cke,DDR_cs_n,inout [3:0] DDR_dm,inout [31:0] DDR_dq,inout [3:0] DDR_dqs_n,DDR_dqs_p,inout DDR_odt,DDR_ras_n,DDR_reset_n,DDR_we_n,output reg [7:0] ps_keys=0);
endmodule
module uart_game_tb;
 reg sys=0;reg [3:0] keys=15;
 design_file dut(.sys_clk(sys),.key_n(keys));
 integer n,active=0,nonblack=0,oldx;
 task publish(input [4:0] mask);
 begin dut.ps.ps_keys={2'b0,~dut.ps.ps_keys[5],mask};repeat(12) @(negedge dut.game_clk);end
 endtask
 initial begin
 repeat(10) @(negedge dut.pclk);
 wait(dut.x==0 && dut.y==0);@(negedge dut.pclk);
 for(n=0;n<1237500;n=n+1) begin
  if(dut.de_d[3]) begin
   active=active+1;
   if((^dut.rgb)===1'bx) $fatal(1,"unknown video pixel");
   if(dut.rgb!=0) nonblack=nonblack+1;
  end
  @(negedge dut.pclk);
 end
 if(active!=921600 || nonblack==0) $fatal(1,"invalid HDMI active raster");
 publish(16);if(dut.game.game_state!=0)$fatal(1,"UART start");
 publish(0);
 oldx=dut.game.r_player_x;publish(8);
 @(posedge dut.vs);repeat(10) @(negedge dut.game_clk);
 if(dut.game.r_player_x<=oldx)$fatal(1,"UART movement");
 publish(0);publish(16);if(!dut.game.r_pause)$fatal(1,"UART pause");
 publish(0);publish(16);if(dut.game.r_pause)$fatal(1,"UART resume");
 $display("PASS: HDMI raster, known RGB, PS publication, UART start/move/pause/resume");$finish;
 end
 initial begin #100000000;$fatal(1,"timeout");end
endmodule
