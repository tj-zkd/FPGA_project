`timescale 1ns/1ps
// Independent low-rate steering clients outside the final spell.
module card7_spawn_cordic(input wire clk,start,input wire [11:0] angle,
 output reg done=0,output reg signed [17:0] cos_out,sin_out);
 reg busy=0, negate;
 reg [4:0] step;
 reg signed [24:0] x,y,z;
 function signed [24:0] atan_step; input [4:0] i; begin case(i)
   0: atan_step=25'sd2097152;
   1: atan_step=25'sd1238021;
   2: atan_step=25'sd654136;
   3: atan_step=25'sd332050;
   4: atan_step=25'sd166669;
   5: atan_step=25'sd83416;
   6: atan_step=25'sd41718;
   7: atan_step=25'sd20860;
   8: atan_step=25'sd10430;
   9: atan_step=25'sd5215;
   10: atan_step=25'sd2608;
   11: atan_step=25'sd1304;
   12: atan_step=25'sd652;
   13: atan_step=25'sd326;
   14: atan_step=25'sd163;
   15: atan_step=25'sd81;
   16: atan_step=25'sd41;
   17: atan_step=25'sd20;
   default: atan_step=0;
 endcase end endfunction
 wire signed [24:0] dx=x>>>step,dy=y>>>step;
 wire signed [24:0] xr=z<0 ? x+dy : x-dy;
 wire signed [24:0] yr=z<0 ? y-dx : y+dx;
 wire signed [24:0] xc=negate ? -xr : xr;
 wire signed [24:0] yc=negate ? -yr : yr;
 always @(posedge clk) begin
  done<=0;
  if(start) begin
   busy<=1;step<=0;x<=25'sd2547003;y<=0;
   negate<=angle>=1024 && angle<3072;
   if(angle>=1024 && angle<3072) z<=$signed({1'b0,angle,12'b0})-25'sd8388608;
   else if(angle>=3072) z<=$signed({1'b0,angle,12'b0})-25'sd16777216;
   else z<=$signed({1'b0,angle,12'b0});
  end else if(busy) begin
   x<=xr;y<=yr;z<=z<0 ? z+atan_step(step) : z-atan_step(step);
   if(step==17) begin cos_out<=(xc+25'sd128)>>>8;sin_out<=(yc+25'sd128)>>>8;done<=1;busy<=0;end
   else step<=step+1'b1;
  end
 end
endmodule

