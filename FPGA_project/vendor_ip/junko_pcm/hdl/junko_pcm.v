`timescale 1ns/1ps
module junko_pcm(input wire [31:0] pcm_in,output wire sample_ce,
 input wire PixelClk,SerialClk,aRst_n,
 input wire [23:0] vid_pData,
 input wire vid_pVDE,vid_pHSync,vid_pVSync,
 output wire oen,TMDS_Clk_p,TMDS_Clk_n,
 output wire [2:0] TMDS_Data_p,TMDS_Data_n);
 wire [2:0] data;
 wire tclk;
 assign oen=1'b1;
 junko_av av(.pcm_in(pcm_in),.sample_ce(sample_ce),.pixel(PixelClk),.serial(SerialClk),.reset_n(aRst_n),
   .de(vid_pVDE),.hs(vid_pHSync),.vs(vid_pVSync),.rgb(vid_pData),
   .data(data),.tclk(tclk));
 OBUFDS clk_out(.I(tclk),.O(TMDS_Clk_p),.OB(TMDS_Clk_n));
 genvar k;
 generate for(k=0;k<3;k=k+1)begin:diff
   OBUFDS lane(.I(data[k]),.O(TMDS_Data_p[k]),.OB(TMDS_Data_n[k]));
 end endgenerate
endmodule
