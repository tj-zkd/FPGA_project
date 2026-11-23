`timescale 1ns / 1ps
// Third spell, Easy. A private half-resolution double buffer allows many
// simultaneous bullets without increasing the existing phases' GPU workload.
module boss_card7_engine #(parameter BULLETS=1024)(
 input wire clk, reset_n, enable, frame_pulse,
 input wire [9:0] boss_x,boss_y,player_x,player_y,scan_x,scan_y,
 input wire [9:0] boss_hp, input wire player_invincible,
 output wire draw, output wire [11:0] color, output reg hit,
 output wire busy, output reg overflow, output reg missed_frame
);
 localparam CW=$clog2(BULLETS);
 localparam [2:0] CLEAR=0,IDLE=1,SPAWN_SELECT=2,SPAWN=3,UPDATE=4,DRAW=5;
 reg [2:0] state; reg [15:0] clear_addr; reg bank, valid, completed;
 (* ram_style="block" *) reg [2:0] bitmap0[0:43007],bitmap1[0:43007];
 reg [2:0] pixel;
 wire signed [15:0] sx=$signed({1'b0,scan_x})-16'sd32, sy=$signed({1'b0,scan_y})-16'sd16;
 wire scan_valid=sx>=0 && sx<384 && sy>=0 && sy<448;
 wire [15:0] scan_addr=sy[8:1]*9'd192+sx[8:1];
 assign draw=enable && valid && pixel[2];
 assign color=pixel[1:0]==0 ? 12'hf55 : pixel[1:0]==1 ? 12'hd7f : pixel[1:0]==2 ? 12'h69f : 12'hf8b;
 assign busy=state!=IDLE;
 reg [BULLETS-1:0] active;
 reg signed [19:0] bx[0:BULLETS-1],by[0:BULLETS-1];
 reg signed [17:0] vx[0:BULLETS-1],vy[0:BULLETS-1];
 reg [7:0] bullet_age[0:BULLETS-1];
 reg [1:0] kind[0:BULLETS-1]; reg [2:0] orientation[0:BULLETS-1];
 reg [CW-1:0] ptr,alloc; reg [CW:0] scanned;
 reg [7:0] stamp; reg [12:0] age; reg [7:0] timer0,timer1,timer2,timer3;
 reg [2:0] enabled_layers; reg [5:0] pending; reg [2:0] group_id;
 reg [5:0] count,index; reg [6:0] base_angle,offset_angle;
 reg [15:0] rng;
 wire [15:0] rng_next={rng[14:0],rng[15]^rng[13]^rng[12]^rng[10]};
 wire gate=age>=93;
 wire start1=gate && !enabled_layers[0] && (boss_hp<=76 || age>=1800);
 wire start2=gate && !enabled_layers[1] && (boss_hp<=48 || age>=3600);
 wire start3=gate && !enabled_layers[2] && (boss_hp<=16 || age>=5400);
 wire fire0=gate && timer0==0;
 wire fire1=start1 || (enabled_layers[0] && timer1==0);
 wire fire2=start2 || (enabled_layers[1] && timer2==0);
 wire fire3=start3 || (enabled_layers[2] && timer3==0);
 function signed [17:0] cos100; input [6:0] a; begin case(a)
            7'd0: cos100 = 18'sd16384;
            7'd1: cos100 = 18'sd16352;
            7'd2: cos100 = 18'sd16255;
            7'd3: cos100 = 18'sd16094;
            7'd4: cos100 = 18'sd15869;
            7'd5: cos100 = 18'sd15582;
            7'd6: cos100 = 18'sd15233;
            7'd7: cos100 = 18'sd14825;
            7'd8: cos100 = 18'sd14357;
            7'd9: cos100 = 18'sd13833;
            7'd10: cos100 = 18'sd13255;
            7'd11: cos100 = 18'sd12624;
            7'd12: cos100 = 18'sd11943;
            7'd13: cos100 = 18'sd11216;
            7'd14: cos100 = 18'sd10444;
            7'd15: cos100 = 18'sd9630;
            7'd16: cos100 = 18'sd8779;
            7'd17: cos100 = 18'sd7893;
            7'd18: cos100 = 18'sd6976;
            7'd19: cos100 = 18'sd6031;
            7'd20: cos100 = 18'sd5063;
            7'd21: cos100 = 18'sd4075;
            7'd22: cos100 = 18'sd3070;
            7'd23: cos100 = 18'sd2053;
            7'd24: cos100 = 18'sd1029;
            7'd25: cos100 = 18'sd0;
            7'd26: cos100 = -18'sd1029;
            7'd27: cos100 = -18'sd2053;
            7'd28: cos100 = -18'sd3070;
            7'd29: cos100 = -18'sd4075;
            7'd30: cos100 = -18'sd5063;
            7'd31: cos100 = -18'sd6031;
            7'd32: cos100 = -18'sd6976;
            7'd33: cos100 = -18'sd7893;
            7'd34: cos100 = -18'sd8779;
            7'd35: cos100 = -18'sd9630;
            7'd36: cos100 = -18'sd10444;
            7'd37: cos100 = -18'sd11216;
            7'd38: cos100 = -18'sd11943;
            7'd39: cos100 = -18'sd12624;
            7'd40: cos100 = -18'sd13255;
            7'd41: cos100 = -18'sd13833;
            7'd42: cos100 = -18'sd14357;
            7'd43: cos100 = -18'sd14825;
            7'd44: cos100 = -18'sd15233;
            7'd45: cos100 = -18'sd15582;
            7'd46: cos100 = -18'sd15869;
            7'd47: cos100 = -18'sd16094;
            7'd48: cos100 = -18'sd16255;
            7'd49: cos100 = -18'sd16352;
            7'd50: cos100 = -18'sd16384;
            7'd51: cos100 = -18'sd16352;
            7'd52: cos100 = -18'sd16255;
            7'd53: cos100 = -18'sd16094;
            7'd54: cos100 = -18'sd15869;
            7'd55: cos100 = -18'sd15582;
            7'd56: cos100 = -18'sd15233;
            7'd57: cos100 = -18'sd14825;
            7'd58: cos100 = -18'sd14357;
            7'd59: cos100 = -18'sd13833;
            7'd60: cos100 = -18'sd13255;
            7'd61: cos100 = -18'sd12624;
            7'd62: cos100 = -18'sd11943;
            7'd63: cos100 = -18'sd11216;
            7'd64: cos100 = -18'sd10444;
            7'd65: cos100 = -18'sd9630;
            7'd66: cos100 = -18'sd8779;
            7'd67: cos100 = -18'sd7893;
            7'd68: cos100 = -18'sd6976;
            7'd69: cos100 = -18'sd6031;
            7'd70: cos100 = -18'sd5063;
            7'd71: cos100 = -18'sd4075;
            7'd72: cos100 = -18'sd3070;
            7'd73: cos100 = -18'sd2053;
            7'd74: cos100 = -18'sd1029;
            7'd75: cos100 = -18'sd0;
            7'd76: cos100 = 18'sd1029;
            7'd77: cos100 = 18'sd2053;
            7'd78: cos100 = 18'sd3070;
            7'd79: cos100 = 18'sd4075;
            7'd80: cos100 = 18'sd5063;
            7'd81: cos100 = 18'sd6031;
            7'd82: cos100 = 18'sd6976;
            7'd83: cos100 = 18'sd7893;
            7'd84: cos100 = 18'sd8779;
            7'd85: cos100 = 18'sd9630;
            7'd86: cos100 = 18'sd10444;
            7'd87: cos100 = 18'sd11216;
            7'd88: cos100 = 18'sd11943;
            7'd89: cos100 = 18'sd12624;
            7'd90: cos100 = 18'sd13255;
            7'd91: cos100 = 18'sd13833;
            7'd92: cos100 = 18'sd14357;
            7'd93: cos100 = 18'sd14825;
            7'd94: cos100 = 18'sd15233;
            7'd95: cos100 = 18'sd15582;
            7'd96: cos100 = 18'sd15869;
            7'd97: cos100 = 18'sd16094;
            7'd98: cos100 = 18'sd16255;
            7'd99: cos100 = 18'sd16352;
 default:cos100=0; endcase end endfunction
 function [255:0] oval_mask; input [2:0] d; begin case(d)
            3'd0: oval_mask=256'h0000008003c003e007e007f007f007f007f007f007f007e007e003e003c00180;
            3'd1: oval_mask=256'h000000000000007c01fc03fc07fc0ff80ff81ff01fe01fc01f801e0000000000;
            3'd2: oval_mask=256'h000000000000000000000ff83ffe7ffe7fff3ffe1ffc03f00000000000000000;
            3'd3: oval_mask=256'h0000000000001f001fc01fe01ff00ff80ff807fc03fc01fc00fc003c00000000;
            3'd4: oval_mask=256'h000000c001e003e003f003f007f007f007f007f007f007f003f003e001e00080;
            3'd5: oval_mask=256'h000000000000003c00fc01fc03fc07fc0ff80ff81ff01fe01fc01f0000000000;
            3'd6: oval_mask=256'h0000000000000000000007e01ffc3ffe7fff3fff3ffe0ff80000000000000000;
            3'd7: oval_mask=256'h0000000000001e001f801fc01fe01ff00ff80ff807fc03fc01fc007c00000000;
 default:oval_mask=0;endcase end endfunction
 function [6:0] norm100;input [9:0] a;begin norm100=a%100;end endfunction
 wire [9:0] ring_step = group_id==0 ? (index*100)/15 :
                         (group_id==1 || group_id==2) ? (index*100)/7 :
                         (group_id==3 || group_id==4) ? (index*5)/2 : (index*100)/24;
 wire [6:0] launch_angle=norm100(base_angle + ring_step + (group_id==5 ? 2 : 0));
 wire [6:0] launch_y_angle=norm100(launch_angle+75);
 wire [6:0] offset_y_angle=norm100(offset_angle+75);
 wire signed [17:0] ux=cos100(launch_angle),uy=cos100(launch_y_angle);
 wire signed [17:0] ox=cos100(offset_angle),oy=cos100(offset_y_angle);
 reg signed [15:0] source_x,source_y; reg [6:0] radius; reg [1:0] spawn_kind;
 reg signed [17:0] spawn_vx,spawn_vy;
 always @* begin
  source_x=$signed({1'b0,boss_x});source_y=$signed({1'b0,boss_y});radius=48;spawn_kind=0;
  spawn_vx=ux;spawn_vy=uy;
  case(group_id)
   1,2:begin source_x=group_id==1?16'sd320:16'sd128;source_y=160;spawn_kind=1;spawn_vx=ux>>>1;spawn_vy=uy>>>1;end
   3,4:begin source_x=group_id==3?16'sd384:16'sd64;source_y=176;spawn_kind=2;spawn_vx=ux-(ux>>>2);spawn_vy=uy-(uy>>>2);end
   5:begin radius=64;spawn_kind=3;spawn_vx=ux<<<1;spawn_vy=uy<<<1;end
  endcase
 end
 wire signed [35:0] ray_x=$signed(ux)*$signed({1'b0,radius});
 wire signed [35:0] ray_y=$signed(uy)*$signed({1'b0,radius});
 wire signed [35:0] off_x=$signed(ox)*18'sd32,off_y=$signed(oy)*18'sd32;
 wire signed [19:0] initial_x=($signed(source_x)<<<6)+(ray_x>>>8)+(group_id==5?0:(off_x>>>8));
 wire signed [19:0] initial_y=($signed(source_y)<<<6)+(ray_y>>>8)+(group_id==5?0:(off_y>>>8));
 wire [2:0] spawn_orientation=(((launch_angle*8+50)/100)+2)%8;
 wire signed [15:0] px=($signed(bx[ptr])>>>7)-16'sd16-16'sd8+$signed({12'b0,stamp[3:0]});
 wire signed [15:0] py=($signed(by[ptr])>>>7)-16'sd8-16'sd8+$signed({12'b0,stamp[7:4]});
 wire pixel_valid=px>=0&&px<192&&py>=0&&py<224;
 wire [15:0] pixel_addr=py[7:0]*9'd192+px[7:0];
 wire [255:0] oval=oval_mask(orientation[ptr]);
 wire signed [5:0] dx=$signed({1'b0,stamp[3:0]})-6'sd8,dy=$signed({1'b0,stamp[7:4]})-6'sd8;
 wire stamp_valid=kind[ptr]==3 ? oval[stamp] : (dx*dx+dy*dy<=16);
 wire signed [15:0] x_int=$signed(bx[ptr])>>>6,y_int=$signed(by[ptr])>>>6;
 wire signed [15:0] player_cx=$signed({1'b0,player_x})+16'sd14,player_cy=$signed({1'b0,player_y})+16'sd23;
 always @(posedge clk) begin
  if(scan_valid) pixel<=bank?bitmap1[scan_addr]:bitmap0[scan_addr];else pixel<=0;
  if(state==CLEAR) begin if(bank)bitmap0[clear_addr]<=0;else bitmap1[clear_addr]<=0;end
  else if(state==DRAW && active[ptr] && stamp_valid && pixel_valid) begin
   if(bank)bitmap0[pixel_addr]<={1'b1,kind[ptr]};else bitmap1[pixel_addr]<={1'b1,kind[ptr]};
  end
 end
 always @(posedge clk or negedge reset_n) begin
  if(!reset_n) begin state<=IDLE;bank<=0;valid<=0;completed<=0;clear_addr<=0;active<=0;ptr<=0;alloc<=0;scanned<=0;stamp<=0;age<=0;timer0<=0;timer1<=0;timer2<=0;timer3<=0;enabled_layers<=0;pending<=0;group_id<=0;count<=1;index<=0;base_angle<=0;offset_angle<=0;rng<=16'h1a2b;hit<=0;overflow<=0;missed_frame<=0;end
  else if(!enable) begin state<=IDLE;bank<=0;valid<=0;completed<=0;clear_addr<=0;active<=0;ptr<=0;alloc<=0;age<=0;timer0<=0;timer1<=0;timer2<=0;timer3<=0;enabled_layers<=0;pending<=0;hit<=0;overflow<=0;missed_frame<=0;rng<=rng_next;end
  else begin
   if(frame_pulse && state!=IDLE)missed_frame<=1;
   case(state)
    IDLE:if(frame_pulse)begin
     if(completed)begin bank<=~bank;valid<=1;completed<=0;end
     state<=CLEAR;clear_addr<=0;ptr<=0;hit<=0;
     age<=age+1'b1;
     pending<={fire3,fire2,fire2,fire1,fire1,fire0};
     if(fire0)timer0<=29;else if(gate&&timer0!=0)timer0<=timer0-1'b1;
     if(fire1)timer1<=39;else if(enabled_layers[0]&&timer1!=0)timer1<=timer1-1'b1;
     if(fire2)timer2<=119;else if(enabled_layers[1]&&timer2!=0)timer2<=timer2-1'b1;
     if(fire3)timer3<=9;else if(enabled_layers[2]&&timer3!=0)timer3<=timer3-1'b1;
     // ins_616 clears existing bullets on entry to layers 2 and 3.
     // Their asynchronous emitters remain active.
     if(start1 || start2)active<=0;
     if(start1)enabled_layers[0]<=1;if(start2)enabled_layers[1]<=1;if(start3)enabled_layers[2]<=1;
    end
    CLEAR:if(clear_addr==43007)begin clear_addr<=0;state<=SPAWN_SELECT;end else clear_addr<=clear_addr+1'b1;
    SPAWN_SELECT:begin
     if(pending!=0)begin
      if(pending[0])group_id<=0;else if(pending[1])group_id<=1;else if(pending[2])group_id<=2;else if(pending[3])group_id<=3;else if(pending[4])group_id<=4;else group_id<=5;
      if(pending[0])begin pending[0]<=0;count<=15;base_angle<=25;end
      else if(pending[1])begin pending[1]<=0;count<=7;base_angle<=rng%100;end
      else if(pending[2])begin pending[2]<=0;count<=7;base_angle<=rng%100;end
      else if(pending[3])begin pending[3]<=0;count<=40;base_angle<=rng%100;end
      else if(pending[4])begin pending[4]<=0;count<=40;base_angle<=rng%100;end
      else begin pending[5]<=0;count<=24;base_angle<=25;end
      offset_angle<=rng_next%100;rng<={rng_next[14:0],rng_next[15]^rng_next[13]^rng_next[12]^rng_next[10]};index<=0;scanned<=0;state<=SPAWN;
     end else begin ptr<=0;state<=UPDATE;end
    end
    SPAWN:begin
     if(!active[alloc])begin
      active[alloc]<=1;bx[alloc]<=initial_x;by[alloc]<=initial_y;vx[alloc]<=spawn_vx;vy[alloc]<=spawn_vy;kind[alloc]<=spawn_kind;orientation[alloc]<=spawn_orientation;bullet_age[alloc]<=0;
      alloc<=alloc+1'b1;scanned<=0;if(index+1>=count)state<=SPAWN_SELECT;else index<=index+1'b1;
     end else if(scanned==BULLETS-1)begin overflow<=1;state<=SPAWN_SELECT;end
     else begin alloc<=alloc+1'b1;scanned<=scanned+1'b1;end
    end
    UPDATE:begin
     if(active[ptr])begin
      bx[ptr]<=bx[ptr]+($signed(vx[ptr])>>>7);by[ptr]<=by[ptr]+($signed(vy[ptr])>>>7);
      if(bullet_age[ptr]!=255)bullet_age[ptr]<=bullet_age[ptr]+1'b1;
      if(bullet_age[ptr]>=30 && (x_int<8||x_int>440||y_int< -8||y_int>488))active[ptr]<=0;
      else if(!player_invincible && x_int>=player_cx-5 && x_int<=player_cx+5 && y_int>=player_cy-5 && y_int<=player_cy+5)begin hit<=1;active[ptr]<=0;end
      stamp<=0;state<=DRAW;
     end else if(ptr==BULLETS-1)begin state<=IDLE;completed<=1;end else ptr<=ptr+1'b1;
    end
    DRAW:if(stamp==255)begin if(ptr==BULLETS-1)begin state<=IDLE;completed<=1;end else begin ptr<=ptr+1'b1;state<=UPDATE;end end else stamp<=stamp+1'b1;
    default:state<=IDLE;
   endcase
  end
 end
endmodule
