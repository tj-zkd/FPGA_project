`timescale 1ns/1ps
module hp_video_tb;
 reg clk=0,rst=0,de=0,frame=0;
 always #5 clk=~clk;
 reg [9:0] x=0,y=0;
 wire [15:0] fetch;
 reg [19:0] cells;
 wire [19:0] pixel;
 wire [31:0] aw,ar;
 wire av,wv,wl,rv,fault;
 wire [63:0] wd;
 reg [63:0] rd,mem[0:32767];
 reg bv=0,rvalid=0,rlast=0,wa=0,ra=0;
 reg [14:0] wp,rp;
 integer tick=0,f,i,j,high=0,nw=0,nr=0,checks=0;
 reg [15:0] lfsr=16'h8315;
 always @(posedge clk)lfsr<={lfsr[14:0],lfsr[15]^lfsr[13]^lfsr[12]^lfsr[10]};
 wire awok=lfsr[3] && !wa && tick%5!=0;
 wire wok=wa && (lfsr[1] || lfsr[0]) && tick%997>64 &&
   !(tick>5000 && tick<=6000);
 wire arok=!ra && tick%4!=0;
 hp_video d(clk,rst,1'b1,frame,de,x,y,fetch,cells,pixel,aw,av,awok,wd,wv,wl,wok,bv,2'b0,ar,rv,arok,rd,rvalid,rlast,2'b0,fault);
 function [19:0] pattern(input integer a,input integer k);
 pattern=(a*1777+17)^(k*39133);
 endfunction
 integer tag=0;
 always @(posedge clk)begin
  tick<=tick+1;cells<=pattern(fetch,tag);
  if(d.level>high)high<=d.level;
  if(fault)$fatal(1,"fault %d %d %d",x,y,d.level);
  bv<=0;rvalid<=0;rlast<=0;
  if(av && awok)begin
   if(aw<32'h1fe80000 || aw>=32'h1fec0000 || aw[6:0]!=0)$fatal(1,"aw");
   wp<=aw[17:3];wa<=1;nw<=nw+1;
  end
  if(wv && wok)begin
   if(wl!=(wp[3:0]==15))$fatal(1,"wlast");
   mem[wp]<=wd;wp<=wp+1;
   if(wl)begin bv<=1;wa<=0;end
  end
  if(rv && arok)begin
   if(ar<32'h1fe80000 || ar>=32'h1fec0000 || ar[6:0]!=0)$fatal(1,"ar");
   rp<=ar[17:3];ra<=1;nr<=nr+1;
  end
  if(ra && lfsr[4])begin
   rvalid<=1;rd<=mem[rp];rp<=rp+1;
   if(rp[3:0]==15)begin rlast<=1;ra<=0;end
  end
 end
 initial begin
  repeat(5)@(negedge clk);rst=1;
  for(f=1;f<=3;f=f+1)begin
   if(f!=3)begin tag=f;frame=1;end
   @(negedge clk);frame=0;repeat(25200)@(negedge clk);
   for(j=0;j<480;j=j+1)begin
    for(i=0;i<640;i=i+1)begin
     de=1;x=i;y=j;@(negedge clk);
     if(i>=32&&i<416&&j>=16&&j<464)begin
      if(pixel!==pattern(((j-16)/2)*192+(i-32)/2,tag))$fatal(1,"pixel %d %d %h %h",i,j,pixel,pattern(((j-16)/2)*192+(i-32)/2,tag));
      checks=checks+1;
     end
    end
    de=0;x=0;repeat(160)@(negedge clk);
   end
   $display("frame %d high %d writes %d reads %d checks %d",f,high,nw,nr,checks);
  end
  if(nw!=1792 || nr!=2688)$fatal(1,"burst count");
  $display("PASS HP1 two frames and pause");$finish;
 end
endmodule
