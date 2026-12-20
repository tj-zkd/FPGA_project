`timescale 1ns/1ps
// AXI3 HP0, one outstanding 16-beat INCR read. Each beat holds four texels.
// Fetch row n+1 while scanning row n. A late or faulty row is transparent.
module junko_lines(
 input clk,reset_n,ready,scan_en,input [9:0] x,y,boss_y,player_y,
 input moving,input [8:0] bx,input [6:0] px,ux,
 output reg [11:0] boss_pixel,player_pixel,output reg [3:0] ui_pixel,
 output reg [31:0] araddr,output reg arvalid,input arready,
 input [63:0] rdata,input rvalid,rlast,input [1:0] rresp,output reg rready);
 reg [63:0] boss[0:255],player[0:63],ui[0:63];
 reg [9:0] target,tag0,tag1;
 reg [3:0] burst,beat;
 reg bad;
 reg [6:0] prow;
 reg [7:0] urow;
 reg [6:0] brow;
 wire [9:0] ny=y+1'b1;
 wire [9:0] by_next=ny-boss_y, py_next=ny-player_y;
 wire [9:0] uy_next=ny-16;
 // Burst groups 0..4 boss, 5..6 player, 7..8 UI.
 function [31:0] address(input [3:0] n);
 begin
  if(n<5) address=32'h1ff00000+({25'd0,brow}<<10)+(n*128);
  else if(n<7) address=32'h1ff20000+({25'd0,prow}<<8)+((n-5)*128);
  else address=32'h1ff30000+({24'd0,urow}<<8)+((n-7)*128);
 end endfunction
 reg launch;
 always @(posedge clk) begin
  if(!reset_n) begin
   arvalid<=0;rready<=0;launch<=0;tag0<=1023;tag1<=1023;
  end else if(launch) begin
   araddr<=address(burst);arvalid<=1;launch<=0;
  end else if(arvalid) begin
   if(arready)begin arvalid<=0;rready<=1;beat<=0;end
  end else if(rready)begin
   if(rvalid)begin
    if(rresp!=0) bad<=1;
    if(rlast)begin
     rready<=0;
     if(burst==8)begin
      if(!bad && rresp==0 && beat==15)begin
       if(target[0])tag1<=target;else tag0<=target;
      end
     end else begin
      if(beat!=15)bad<=1;
      burst<=burst+1'b1;launch<=1;
     end
    end else beat<=beat+1'b1;
   end
  end else if(ready && scan_en && x==1 && y<479)begin
   target<=ny;burst<=0;launch<=1;bad<=0;
   if(ny[0])tag1<=1023;else tag0<=1023;
   brow<=by_next<74 ? by_next[6:0] : 0;
   prow<=(moving ? 7'd46 : 7'd0)+(py_next<46 ? py_next[6:0] : 7'd0);
   urow<=ny>=16 ? uy_next[8:1] : 0;
  end
 end
 reg [63:0] bq,pq,uq;
 reg [1:0] bl,pl,ul;
 reg valid;
 always @(posedge clk)begin
  if(rvalid && rready)begin
   if(burst<5)boss[{target[0],burst[2:0],beat}]<=rdata;
   else if(burst<7)player[{target[0],~burst[0],beat}]<=rdata;
   else ui[{target[0],~burst[0],beat}]<=rdata;
  end
  bq<=boss[{y[0],bx[8:2]}];pq<=player[{y[0],px[6:2]}];uq<=ui[{y[0],ux[6:2]}];
  bl<=bx[1:0];pl<=px[1:0];ul<=ux[1:0];
  valid<=scan_en && (y[0]?tag1:tag0)==y;
  boss_pixel<=valid ? bq[16*bl+:12] : 12'hf0f;
  player_pixel<=valid ? pq[16*pl+:12] : 12'hf0f;
  ui_pixel<=valid ? uq[16*ul+:4] : 0;
 end
endmodule
