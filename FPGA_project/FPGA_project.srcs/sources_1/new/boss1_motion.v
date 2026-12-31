`timescale 1ns/1ps
// Easy Boss1 movement: ECL 412(60,4,1.9), once every 180 frames.
// Position is stored as Q13 to preserve subpixel deceleration.
module boss1_motion #(parameter DUAL=0)(
 output [11:0] steer_index,input [31:0] steer_value,
 input wire clk,reset_n,enable,frame_pulse,
 input wire [9:0] initial_x,initial_y,player_x,
 output wire [9:0] x,y,output reg moving,output reg direction_right,
 output reg [15:0] rng_state,
 input spell_mode, input spell_launch, input [15:0] spell_seed
);
 // Both controllers use the same Q13 position, steering and RNG.
 wire spell=DUAL ? spell_mode : 1'b0;
 wire signed [23:0] MIN_X=spell ? 24'sd622592 : 24'sd458752;
 wire signed [23:0] MAX_X=spell ? 24'sd2588672 : 24'sd2752512;
 wire signed [23:0] MIN_Y=spell ? 24'sd811008 : 24'sd843776;
 wire signed [23:0] MAX_Y=spell ? 24'sd942080 : 24'sd909312;
 reg initialized,calc_wait;reg [7:0] elapsed;reg [6:0] remaining;
 reg signed [23:0] pos_x,pos_y;reg signed [17:0] unit_x,unit_y;
 reg [11:0] selected_angle;
 reg signed [13:0] candidate;
 // Capture the already selected direction ahead of the CORDIC launch edge.
 reg [11:0] candidate_angle_q;
 reg [15:0] entropy;
 always @(posedge clk)begin
  candidate_angle_q<=candidate[11:0];
  if(!reset_n)entropy<=16'h1;
  else entropy<={entropy[14:0],entropy[15]^entropy[13]^entropy[12]^entropy[10]};
 end
 function [47:0] random32;input [15:0] seed;reg [15:0] hi,mid,lo,next_seed;begin
  hi=(seed^16'h9630)-16'h6553;mid={hi[13:0],hi[15:14]};
  lo=(mid^16'h9630)-16'h6553;next_seed={lo[13:0],lo[15:14]};random32={next_seed,hi,lo};
 end endfunction
 wire [47:0] rnd=random32(rng_state);
 wire signed [12:0] signed_angle=$signed({(rnd[31]^1'b1),rnd[30:20]});
 wire [12:0] signed_angle_mag=signed_angle[12] ? -signed_angle : signed_angle;
 wire [27:0] signed_angle_div3_product=signed_angle_mag*15'd21846;
 wire signed [13:0] signed_angle_div3=signed_angle[12] ?
      -$signed({2'b0,signed_angle_div3_product[27:16]}) :
       $signed({2'b0,signed_angle_div3_product[27:16]});
 wire [15:0] mixed=(rnd[47:32]^16'h9630)-16'h6553;
 wire [15:0] next16={mixed[13:0],mixed[15:14]};
 reg signed [13:0] signed_angle_div3_q,signed_angle_div4_q;
 reg [1:0] next16_mod3_q;
 always @(posedge clk)begin
  signed_angle_div3_q<=signed_angle_div3;
  signed_angle_div4_q<=signed_angle/4;
  next16_mod3_q<=next16%3;
 end
 wire signed [15:0] center_x=($signed(pos_x)>>>13)+16'sd28;
 wire signed [15:0] center_y=($signed(pos_y)>>>13)+16'sd37;
 reg [15:0] seed_after;
 always @* begin
  if(center_x<(spell ? 16'sd164 : 16'sd154))begin candidate=signed_angle_div3_q;seed_after=rnd[47:32];end
  else if(center_x>(spell ? 16'sd284 : 16'sd294))begin candidate=signed_angle_div3_q+2048;if(candidate>2047)candidate=candidate-4096;seed_after=rnd[47:32];end
  else begin
   candidate=signed_angle_div4_q;seed_after=next16;
   if(player_x>center_x ? next16_mod3_q==0 : next16_mod3_q!=0)candidate=candidate+2048;
  end
  if(center_y<(spell ? 16'sd140 : 16'sd142) && candidate<0)candidate=-candidate;
  else if(center_y>(spell ? 16'sd148 : 16'sd146) && candidate>0)candidate=-candidate;
  if(candidate>=992 && candidate<=1056)candidate=candidate<1024?991:1057;
  else if(candidate>=-1056 && candidate<=-992)candidate=candidate< -1024?-1057:-991;
 end
 wire launch=spell ? spell_launch : elapsed==179;
 wire cordic_done;wire signed [17:0] cos_v,sin_v;
 steering_client u_trig(.clk(clk),.reset_n(reset_n),.index(steer_index),.cached(steer_value),.start(enable && frame_pulse && initialized && launch),
  .angle(candidate_angle_q),.done(cordic_done),.cos_out(cos_v),.sin_out(sin_v));
 function [23:0] speed_for_remaining;input [6:0] rem;begin
  case(rem)
   0: speed_for_remaining=24'd0;
   1: speed_for_remaining=24'd0;
   2: speed_for_remaining=24'd259;
   3: speed_for_remaining=24'd518;
   4: speed_for_remaining=24'd778;
   5: speed_for_remaining=24'd1037;
   6: speed_for_remaining=24'd1297;
   7: speed_for_remaining=24'd1556;
   8: speed_for_remaining=24'd1815;
   9: speed_for_remaining=24'd2075;
   10: speed_for_remaining=24'd2334;
   11: speed_for_remaining=24'd2594;
   12: speed_for_remaining=24'd2853;
   13: speed_for_remaining=24'd3113;
   14: speed_for_remaining=24'd3372;
   15: speed_for_remaining=24'd3631;
   16: speed_for_remaining=24'd3891;
   17: speed_for_remaining=24'd4150;
   18: speed_for_remaining=24'd4410;
   19: speed_for_remaining=24'd4669;
   20: speed_for_remaining=24'd4928;
   21: speed_for_remaining=24'd5188;
   22: speed_for_remaining=24'd5447;
   23: speed_for_remaining=24'd5707;
   24: speed_for_remaining=24'd5966;
   25: speed_for_remaining=24'd6226;
   26: speed_for_remaining=24'd6485;
   27: speed_for_remaining=24'd6744;
   28: speed_for_remaining=24'd7004;
   29: speed_for_remaining=24'd7263;
   30: speed_for_remaining=24'd7523;
   31: speed_for_remaining=24'd7782;
   32: speed_for_remaining=24'd8041;
   33: speed_for_remaining=24'd8301;
   34: speed_for_remaining=24'd8560;
   35: speed_for_remaining=24'd8820;
   36: speed_for_remaining=24'd9079;
   37: speed_for_remaining=24'd9339;
   38: speed_for_remaining=24'd9598;
   39: speed_for_remaining=24'd9857;
   40: speed_for_remaining=24'd10117;
   41: speed_for_remaining=24'd10376;
   42: speed_for_remaining=24'd10636;
   43: speed_for_remaining=24'd10895;
   44: speed_for_remaining=24'd11154;
   45: speed_for_remaining=24'd11414;
   46: speed_for_remaining=24'd11673;
   47: speed_for_remaining=24'd11933;
   48: speed_for_remaining=24'd12192;
   49: speed_for_remaining=24'd12452;
   50: speed_for_remaining=24'd12711;
   51: speed_for_remaining=24'd12970;
   52: speed_for_remaining=24'd13230;
   53: speed_for_remaining=24'd13489;
   54: speed_for_remaining=24'd13749;
   55: speed_for_remaining=24'd14008;
   56: speed_for_remaining=24'd14267;
   57: speed_for_remaining=24'd14527;
   58: speed_for_remaining=24'd14786;
   59: speed_for_remaining=24'd15046;
   60: speed_for_remaining=24'd15305;
   default: speed_for_remaining=0;
  endcase
 end endfunction
 // Replace division by the exact 30-entry table, evaluated one
 // cycle before the multiplier. Preserve the spell's registered result.
 function [15:0] spell_speed; input [6:0] rem;begin
 case(rem)
   2:spell_speed=16'd546;
   3:spell_speed=16'd1092;
   4:spell_speed=16'd1638;
   5:spell_speed=16'd2184;
   6:spell_speed=16'd2730;
   7:spell_speed=16'd3276;
   8:spell_speed=16'd3822;
   9:spell_speed=16'd4369;
   10:spell_speed=16'd4915;
   11:spell_speed=16'd5461;
   12:spell_speed=16'd6007;
   13:spell_speed=16'd6553;
   14:spell_speed=16'd7099;
   15:spell_speed=16'd7645;
   16:spell_speed=16'd8192;
   17:spell_speed=16'd8738;
   18:spell_speed=16'd9284;
   19:spell_speed=16'd9830;
   20:spell_speed=16'd10376;
   21:spell_speed=16'd10922;
   22:spell_speed=16'd11468;
   23:spell_speed=16'd12014;
   24:spell_speed=16'd12561;
   25:spell_speed=16'd13107;
   26:spell_speed=16'd13653;
   27:spell_speed=16'd14199;
   28:spell_speed=16'd14745;
   29:spell_speed=16'd15291;
   30:spell_speed=16'd15837;
   default:spell_speed=0;
 endcase
 end endfunction
 reg [15:0] speed_q;
 reg signed [34:0] saved_x,saved_y;
 wire signed [34:0] product_x=$signed(unit_x)*$signed({1'b0,speed_q});
 wire signed [34:0] product_y=$signed(unit_y)*$signed({1'b0,speed_q});
 always @(posedge clk)begin
   speed_q<=spell ? spell_speed(remaining) : (!reset_n || !enable ? 0 : speed_for_remaining(remaining));
   saved_x<=product_x;saved_y<=product_y;
 end
 wire signed [34:0] mx=spell ? saved_x : product_x;
 wire signed [34:0] my=spell ? saved_y : product_y;
 wire signed [24:0] next_x=$signed(pos_x)+(mx>>>14);
 wire signed [24:0] next_y=$signed(pos_y)+(my>>>14);
 assign x=initialized ? pos_x[22:13] : initial_x;assign y=initialized ? pos_y[22:13] : (spell ? initial_y : 10'd107);
 always @(posedge clk)begin
  if(!reset_n || !enable)begin initialized<=0;elapsed<=0;remaining<=0;pos_x<=0;pos_y<=0;unit_x<=0;unit_y<=0;moving<=0;direction_right<=1;calc_wait<=0;selected_angle<=0;rng_state<=spell ? spell_seed : (reset_n?entropy:16'h1);end
  else begin
   if(cordic_done && calc_wait)begin unit_x<=cos_v;unit_y<=sin_v;remaining<=spell ? 30 : 60;moving<=1;direction_right<=cos_v>=0;calc_wait<=0;end
   if(frame_pulse)begin
    if(!initialized)begin initialized<=1;pos_x<=$signed({1'b0,initial_x,13'b0});pos_y<=spell ? $signed({1'b0,initial_y,13'b0}) : 24'sd876544;elapsed<=1;end
    else begin
     if(launch)begin elapsed<=0;calc_wait<=1;selected_angle<=candidate[11:0];rng_state<=seed_after;end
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
// Preserve the single-controller interface for standalone simulations.
module boss2_spell_motion(output [11:0] steer_index,input [31:0] steer_value,
 input clk,reset_n,enable,frame_pulse,start_move,input [15:0] seed,
 input [9:0] initial_x,initial_y,player_x,output [9:0] x,y,output moving,direction_right,output [15:0] rng_state);
 boss1_motion #(.DUAL(1)) unit(.steer_index(steer_index),.steer_value(steer_value),
  .clk(clk),.reset_n(reset_n),.enable(enable),.frame_pulse(frame_pulse),
  .spell_mode(1'b1),.spell_launch(start_move),.spell_seed(seed),
  .initial_x(initial_x),.initial_y(initial_y),.player_x(player_x),
  .x(x),.y(y),.moving(moving),.direction_right(direction_right),.rng_state(rng_state));
endmodule
