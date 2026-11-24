`timescale 1ns/1ps
// Easy Boss1 movement: ECL 412(60,4,1.9), once every 180 frames.
// Position is stored as Q13 to preserve subpixel deceleration.
module boss1_motion(
 input wire clk,reset_n,enable,frame_pulse,
 input wire [9:0] initial_x,initial_y,player_x,
 output wire [9:0] x,y,output reg moving,output reg direction_right,
 output reg [15:0] rng_state
);
 localparam signed [23:0] MIN_X=24'sd458752,MAX_X=24'sd2752512; // 56..336
 localparam signed [23:0] MIN_Y=24'sd843776,MAX_Y=24'sd909312;  // 103..111
 reg initialized,calc_wait;reg [7:0] elapsed;reg [6:0] remaining;
 reg signed [23:0] pos_x,pos_y;reg signed [17:0] unit_x,unit_y;
 reg [11:0] selected_angle;
 reg [15:0] entropy;
 always @(posedge clk)begin
  if(!reset_n)entropy<=16'h1;
  else entropy<={entropy[14:0],entropy[15]^entropy[13]^entropy[12]^entropy[10]};
 end
 function [47:0] random32;input [15:0] seed;reg [15:0] hi,mid,lo,next_seed;begin
  hi=(seed^16'h9630)-16'h6553;mid={hi[13:0],hi[15:14]};
  lo=(mid^16'h9630)-16'h6553;next_seed={lo[13:0],lo[15:14]};random32={next_seed,hi,lo};
 end endfunction
 wire [47:0] rnd=random32(rng_state);
 wire signed [12:0] signed_angle=$signed({(rnd[31]^1'b1),rnd[30:20]});
 wire [15:0] mixed=(rnd[47:32]^16'h9630)-16'h6553;
 wire [15:0] next16={mixed[13:0],mixed[15:14]};
 wire signed [15:0] center_x=($signed(pos_x)>>>13)+16'sd28;
 wire signed [15:0] center_y=($signed(pos_y)>>>13)+16'sd37;
 reg signed [13:0] candidate;
 reg [15:0] seed_after;
 always @* begin
  if(center_x<154)begin candidate=signed_angle/3;seed_after=rnd[47:32];end
  else if(center_x>294)begin candidate=signed_angle/3+2048;if(candidate>2047)candidate=candidate-4096;seed_after=rnd[47:32];end
  else begin
   candidate=signed_angle/4;seed_after=next16;
   if(player_x>center_x ? next16%3==0 : next16%3!=0)candidate=candidate+2048;
  end
  if(center_y<142 && candidate<0)candidate=-candidate;
  else if(center_y>146 && candidate>0)candidate=-candidate;
  if(candidate>=992 && candidate<=1056)candidate=candidate<1024?991:1057;
  else if(candidate>=-1056 && candidate<=-992)candidate=candidate< -1024?-1057:-991;
 end
 wire cordic_done;wire signed [17:0] cos_v,sin_v;
 card7_spawn_cordic u_trig(.clk(clk),.start(enable && frame_pulse && initialized && elapsed==179),
  .angle(candidate[11:0]),.done(cordic_done),.cos_out(cos_v),.sin_out(sin_v));
 wire [23:0] speed_q13=((remaining-1'b1)*24'd15565)/60;
 wire signed [41:0] mx=$signed(unit_x)*$signed({1'b0,speed_q13});
 wire signed [41:0] my=$signed(unit_y)*$signed({1'b0,speed_q13});
 wire signed [24:0] next_x=$signed(pos_x)+(mx>>>14);
 wire signed [24:0] next_y=$signed(pos_y)+(my>>>14);
 assign x=initialized ? pos_x[22:13] : initial_x;assign y=initialized ? pos_y[22:13] : 10'd107;
 always @(posedge clk)begin
  if(!reset_n || !enable)begin initialized<=0;elapsed<=0;remaining<=0;pos_x<=0;pos_y<=0;unit_x<=0;unit_y<=0;moving<=0;direction_right<=1;calc_wait<=0;selected_angle<=0;rng_state<=reset_n?entropy:16'h1;end
  else begin
   if(cordic_done && calc_wait)begin unit_x<=cos_v;unit_y<=sin_v;remaining<=60;moving<=1;direction_right<=cos_v>=0;calc_wait<=0;end
   if(frame_pulse)begin
    if(!initialized)begin initialized<=1;pos_x<=$signed({1'b0,initial_x,13'b0});pos_y<=24'sd876544;elapsed<=1;end
    else begin
     if(elapsed==179)begin elapsed<=0;calc_wait<=1;selected_angle<=candidate[11:0];rng_state<=seed_after;end
     else elapsed<=elapsed+1'b1;
     if(remaining!=0)begin
      if(next_x<MIN_X)pos_x<=MIN_X;else if(next_x>MAX_X)pos_x<=MAX_X;else pos_x<=next_x;
      if(next_y<MIN_Y)pos_y<=MIN_Y;else if(next_y>MAX_Y)pos_y<=MAX_Y;else pos_y<=next_y;
      remaining<=remaining-1'b1;if(remaining==1)moving<=0;
     end
    end
   end
  end
 end
endmodule
