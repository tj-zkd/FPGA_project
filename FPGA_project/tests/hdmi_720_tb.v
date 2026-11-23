`timescale 1ns/1ps
module video_clock(input clk_in1,reset,output clk_out1,clk_out2,clk_out3,locked);assign clk_out1=clk_in1;assign clk_out2=clk_in1;assign clk_out3=clk_in1;assign locked=1'b1;endmodule
module rgb2dvi_0(input [23:0] vid_pData,input vid_pVDE,vid_pHSync,vid_pVSync,PixelClk,SerialClk,aRst_n,output TMDS_Clk_p,TMDS_Clk_n,output [2:0] TMDS_Data_p,TMDS_Data_n,output oen);endmodule
module uart_ps_wrapper(inout [53:0] FIXED_IO_0_mio,inout FIXED_IO_0_ps_clk,FIXED_IO_0_ps_porb,FIXED_IO_0_ps_srstb,FIXED_IO_0_ddr_vrn,FIXED_IO_0_ddr_vrp,inout [14:0] DDR_addr,inout [2:0] DDR_ba,inout DDR_cas_n,DDR_ck_n,DDR_ck_p,DDR_cke,DDR_cs_n,inout [3:0] DDR_dm,inout [31:0] DDR_dq,inout [3:0] DDR_dqs_n,DDR_dqs_p,inout DDR_odt,DDR_ras_n,DDR_reset_n,DDR_we_n,output [7:0] ps_keys);assign ps_keys=0;endmodule
module ps_keyboard #(parameter TIMEOUT_CYCLES=1)(input clk,reset_n,input [5:0] ps_word,output [4:0] keys);assign keys=0;endmodule
module touhou_core(input pixel_clk,reset_n,input [9:0] scan_x,scan_y,input scan_en,scan_vs,input i_btn_up,i_btn_down,i_btn_left,i_btn_right,i_btn_start,output [11:0] vga_data_pin);
reg [11:0] a,b,c,d;always @(posedge pixel_clk)begin a<=scan_en?12'h123:0;b<=a;c<=b;d<=c;end assign vga_data_pin=d;endmodule
module hdmi_720_tb;
reg clk=0;always #5 clk=~clk;design_file d(.sys_clk(clk),.key_n(4'hf));
integer i,active,view,hcount,vcount;reg [9:0] prevgx,prevgy;
initial begin
 repeat(10)@(negedge clk);wait(d.x==0&&d.y==0);@(negedge clk);
 active=0;view=0;hcount=0;vcount=0;
 for(i=0;i<1237500;i=i+1)begin
  if(d.de_d[3]) active=active+1;
  if(d.de_d[3]&&d.view_d[3]) begin view=view+1;if(d.rgb!==24'h112233)$fatal(1,"view alignment");end
  if(d.de_d[3]&&!d.view_d[3]&&d.rgb!==0)$fatal(1,"outside view alignment");
  if(d.hs_d[3])hcount=hcount+1;if(d.vs_d[3])vcount=vcount+1;
  if(d.in_view)begin
   if(d.gx>639||d.gy>479)$fatal(1,"mapping out of bounds");
   if(d.x==160&&d.y==0&&(d.gx!=0||d.gy!=0))$fatal(1,"origin");
   if(d.x==1119&&d.y==719&&(d.gx!=639||d.gy!=479))$fatal(1,"end");
  end
  @(negedge clk);
 end
 if(active!=921600||view!=691200||hcount!=30000||vcount!=8250)$fatal(1,"raster %0d %0d %0d %0d",active,view,hcount,vcount);
 $display("PASS 720p raster, 3:2 mapping, sync widths and four-cycle alignment");$finish;
end
endmodule
