`timescale 1ns/1ps
// Easy BossCard1. Each radial seed owns its own trace; moving laser seeds
// convert to a 14-pixel-wide, up-to-128-pixel-long beam.
module boss_card1_engine #(parameter N=512)(
 input wire clk,reset_n,enable,frame_pulse,
 input wire [9:0] boss_x,boss_y,player_x,player_y,scan_x,scan_y,
 input wire player_invincible,
 input wire [15:0] rng_seed,
 output wire draw,output wire [11:0] color,output wire [1:0] opacity,output reg hit,
 output wire busy,output reg overflow,output reg missed_frame
);
 localparam W=$clog2(N);
 localparam [3:0] IDLE=0,CLEAR=1,SPAWN=2,FETCH=3,TRACE=4,PREP=5,DRAW=6,SPAWN_PREP=7,SPAWN_WAIT=8;
 reg [3:0] state;reg [15:0] clear_addr;reg bank,valid,complete;
 (* ram_style="block" *) reg [4:0] bmp0[0:43007],bmp1[0:43007];
 reg [4:0] pixel0,pixel1;reg scan_bank,scan_ok;
 wire signed [15:0] sx=$signed({1'b0,scan_x})-16'sd32,sy=$signed({1'b0,scan_y})-16'sd16;
 wire scan_in_bounds=sx>=0&&sx<384&&sy>=0&&sy<448;
 wire [15:0] scan_addr=sy[8:1]*9'd192+sx[8:1];
 wire [4:0] pixel=scan_ok?(scan_bank?pixel1:pixel0):0;
 assign draw=enable&&valid&&pixel[4];
 assign opacity=pixel[2:1];
 assign color=pixel[3] ? (pixel[0] ? 12'hfcc : 12'hf33) : (pixel[0] ? 12'hbbf : 12'h33f);
 assign busy=state!=IDLE;
 reg [N-1:0] active;
 // Q6 origin, Q14 unit vector, phase age and trace kind.
 (* ram_style="block" *) reg [84:0] objects[0:N-1];reg [84:0] obj;
 wire signed [19:0] ox,oy;wire signed [16:0] ux,uy;wire [8:0] age;wire [1:0] kind;
 assign {ox,oy,ux,uy,age,kind}=obj;
 (* rom_style="block" *) reg [31:0] trajectory[0:2047];
 initial $readmemh("game_assets/card1_trace.mem",trajectory);
 reg [31:0] trace_q;
 wire [17:0] radial=trace_q[31:14];wire [13:0] length_q=trace_q[13:0];
 wire signed [35:0] product_x=$signed(ux)*$signed({1'b0,radial});
 wire signed [35:0] product_y=$signed(uy)*$signed({1'b0,radial});
 wire signed [19:0] center_x=$signed(ox)+(product_x>>>14);
 wire signed [19:0] center_y=$signed(oy)+(product_y>>>14);
 wire signed [32:0] tip_product_x=$signed(ux)*$signed({1'b0,length_q});
 wire signed [32:0] tip_product_y=$signed(uy)*$signed({1'b0,length_q});
 wire signed [19:0] tip_x=center_x+(tip_product_x>>>14);
 wire signed [19:0] tip_y=center_y+(tip_product_y>>>14);
 function laser_offscreen;input signed [19:0] x,y;begin
  laser_offscreen=(x<=20'sd1152)||(x>=20'sd27520)||(y<=20'sd128)||(y>=20'sd30592);
 end endfunction
 wire bullet_offscreen=(center_x<=20'sd1536)||(center_x>=20'sd27136)||
                        (center_y<=-20'sd3584)||(center_y>=20'sd30208);
 wire should_cull=(length_q==0) ? (age>=5 && bullet_offscreen) :
                   (age>=105 && laser_offscreen(center_x,center_y) && laser_offscreen(tip_x,tip_y));

 reg signed [19:0] xq,yq;reg [13:0] lenq;
 reg [W-1:0] ptr,alloc;reg [W:0] scanned;
 reg [11:0] stamp;reg [8:0] wait_frames;reg [2:0] scheduler;reg [2:0] small_index;reg second_cycle;
 reg [7:0] pending_count,spawn_total,spawn_index;reg [11:0] base_angle,small_base;reg [31:0] rng_upper_draws;
 reg [15:0] random_seed;
 function [47:0] random32;input [15:0] seed;reg [15:0] hi,mid,lo,next_seed;begin
  hi=(seed^16'h9630)-16'h6553;mid={hi[13:0],hi[15:14]};
  lo=(mid^16'h9630)-16'h6553;next_seed={lo[13:0],lo[15:14]};
  random32={next_seed,hi,lo};
 end endfunction
 wire [47:0] random_value=random32(random_seed);
 wire [11:0] random_angle=random_value[31:20]^12'h800;
 reg spawn_small;
 // Reuse the 4096-direction CORDIC used by the third spell.
 wire [7:0] projectile_index=spawn_index>>1;
 wire [19:0] angle_numerator=projectile_index*4096+(spawn_index[0]?2048:0);
 wire [11:0] angle=base_angle+(spawn_small ? angle_numerator/15 : angle_numerator/48);
 wire cordic_done;wire signed [17:0] cordic_cos,cordic_sin;
 reg signed [16:0] spawn_ux,spawn_uy;
 card7_spawn_cordic u_card1_cordic(.clk(clk),.start(state==SPAWN_PREP),.angle(angle),
      .done(cordic_done),.cos_out(cordic_cos),.sin_out(cordic_sin));
 wire signed [19:0] spawn_ox=$signed({1'b0,boss_x,6'b0}),spawn_oy=$signed({1'b0,boss_y,6'b0});
 wire [1:0] spawn_kind={spawn_small,spawn_index[0]};
 wire beam=kind[0] && lenq!=0;
 wire birth=!beam && age<15;
 // ANM script40 scales its 30px birth sprite from 3.0 to 0.5
 // with mode-4 ease-out over 15 frames. Coordinates are 2px per cell.
 function [5:0] birth_width;input [3:0] frame;begin case(frame)
  0:birth_width=45;1:birth_width=41;2:birth_width=36;3:birth_width=32;
  4:birth_width=28;5:birth_width=25;6:birth_width=21;7:birth_width=19;
  8:birth_width=16;9:birth_width=14;10:birth_width=12;11:birth_width=11;
  12:birth_width=9;13:birth_width=9;14:birth_width=8;default:birth_width=8;
 endcase end endfunction
 wire [5:0] birth_cells=birth_width(age[3:0]);
 function [13:0] birth_reciprocal;input [3:0] frame;begin case(frame)
  0:birth_reciprocal=1457;1:birth_reciprocal=1599;2:birth_reciprocal=1821;
  3:birth_reciprocal=2048;4:birth_reciprocal=2341;5:birth_reciprocal=2622;
  6:birth_reciprocal=3121;7:birth_reciprocal=3450;8:birth_reciprocal=4096;
  9:birth_reciprocal=4682;10:birth_reciprocal=5462;11:birth_reciprocal=5958;
  12,13:birth_reciprocal=7282;default:birth_reciprocal=8192;
 endcase end endfunction
 wire [13:0] birth_recip=birth_reciprocal(age[3:0]);
 wire [19:0] birth_ux_num=stamp[5:0]*birth_recip,birth_uy_num=stamp[11:6]*birth_recip;
 wire [3:0] birth_u=birth_ux_num[15:12],birth_v=birth_uy_num[15:12];
 wire [255:0] birth_mask=256'h0000000007c00fe03ff83ff83ff87ffc7ffc3ff83ff83ff81ff007c000000000;
 wire birth_visible=age>=2 && birth_mask[{birth_v,birth_u}];
 wire [6:0] segment=stamp[9:3];wire [2:0] cross_idx=stamp[2:0];
 wire signed [16:0] along=beam?$signed({1'b0,segment,1'b0}):0;
 wire signed [16:0] lateral=beam?($signed({1'b0,cross_idx})-3)*2:0;
 wire signed [35:0] rx=$signed(ux)*$signed(along)+$signed(uy)*$signed(lateral);
 wire signed [35:0] ry=$signed(uy)*$signed(along)-$signed(ux)*$signed(lateral);
 wire signed [15:0] dx=beam ? ($signed(rx)>>>14) : birth ? (($signed({1'b0,stamp[5:0]})-$signed({1'b0,birth_cells>>1}))*2) : (($signed({1'b0,stamp[3:0]})-8)*2+1);
 wire signed [15:0] dy=beam ? ($signed(ry)>>>14) : birth ? (($signed({1'b0,stamp[11:6]})-$signed({1'b0,birth_cells>>1}))*2) : (($signed({1'b0,stamp[7:4]})-8)*2+1);
 wire signed [15:0] px=($signed(xq)>>>6)-16'sd32+dx;
 wire signed [15:0] py=($signed(yq)>>>6)-16'sd16+dy;
 wire pixel_ok=px>=0&&px<384&&py>=0&&py<448;
 wire [15:0] write_addr=(py>>>1)*192+(px>>>1);
 wire sprite_cell=stamp[3:0]>=4 && stamp[3:0]<12 && stamp[7:4]>=4 && stamp[7:4]<12;
 wire [5:0] sprite_index={(stamp[6:4]-3'd4),(stamp[2:0]-3'd4)};
 wire [63:0] sprite_mask=64'h3c7effffffff7e3c;
 wire [63:0] sprite_highlight=kind[1] ? 64'h00187c7e7e7c1800 : 64'h00187c7e7e7c3800;
 wire highlight=beam ? (cross_idx>=2 && cross_idx<=4) : sprite_highlight[sprite_index];
 wire [1:0] alpha=birth ? (age<6 ? 0 : age<10 ? 1 : age<14 ? 2 : 3) : 3;
 wire visible=beam?(segment*2 < (lenq>>>6) && cross_idx<7):
                (birth ? birth_visible : (sprite_cell && sprite_mask[sprite_index]));
 wire [11:0] end_stamp=beam ? 12'd511 : 12'd255;
 wire last_stamp=birth ? (stamp[5:0]==birth_cells-1 && stamp[11:6]==birth_cells-1) : stamp==end_stamp;
 wire [10:0] pcx={1'b0,player_x}+11'd14,pcy={1'b0,player_y}+11'd23;
 wire signed [21:0] bullet_dx=($signed(center_x)>>>2)-($signed({1'b0,pcx})<<<4);
 wire signed [21:0] bullet_dy=($signed(center_y)>>>2)-($signed({1'b0,pcy})<<<4);
 wire bullet_near=bullet_dx>=-128 && bullet_dx<=128 && bullet_dy>=-128 && bullet_dy<=128;
 wire signed [9:0] bullet_dx_small=bullet_dx[9:0],bullet_dy_small=bullet_dy[9:0];
 wire [20:0] bullet_dist2=bullet_dx_small*bullet_dx_small+bullet_dy_small*bullet_dy_small;
 wire bullet_hit=bullet_near && bullet_dist2<21'd5120;

 // ins_610 sets width 14 and a moving-laser collision flag of 1.
 // The reference trims 10% from each end and uses a 7px hit width.
 // The default player laser half-size is 1px.
 wire signed [26:0] beam_player_dx=($signed({1'b0,pcx})<<<6)-$signed(xq);
 wire signed [26:0] beam_player_dy=($signed({1'b0,pcy})<<<6)-$signed(yq);
 wire signed [45:0] beam_dot_x=$signed(beam_player_dx)*$signed(ux);
 wire signed [45:0] beam_dot_y=$signed(beam_player_dy)*$signed(uy);
 wire signed [45:0] beam_cross_x=$signed(beam_player_dx)*$signed(uy);
 wire signed [45:0] beam_cross_y=$signed(beam_player_dy)*$signed(ux);
 wire signed [20:0] beam_along=(beam_dot_x+beam_dot_y)>>>14;
 wire signed [20:0] beam_side=(beam_cross_y-beam_cross_x)>>>14;
 wire signed [20:0] beam_trim=lenq/10;
 wire beam_contact=active[ptr] && beam && lenq>14'd1024 && !player_invincible &&
   beam_along>=beam_trim-64 && beam_along<=($signed({1'b0,lenq})-beam_trim+64) &&
   beam_side>=-288 && beam_side<=288;

 always @(posedge clk)begin
  scan_bank<=bank;scan_ok<=scan_in_bounds;if(scan_in_bounds&&!bank)pixel0<=bmp0[scan_addr];if(scan_in_bounds&&bank)pixel1<=bmp1[scan_addr];
  if(state==CLEAR)begin if(bank)bmp0[clear_addr]<=0;else bmp1[clear_addr]<=0;end
  else if(state==DRAW&&active[ptr]&&visible&&pixel_ok)begin if(bank)bmp0[write_addr]<={1'b1,kind[1],alpha,highlight};else bmp1[write_addr]<={1'b1,kind[1],alpha,highlight};end
  if(state==FETCH)obj<=objects[ptr];
  if(state==TRACE)trace_q<=trajectory[{kind,age}];
  if(state==SPAWN && !active[alloc])objects[alloc]<={spawn_ox,spawn_oy,spawn_ux,spawn_uy,9'd0,spawn_kind};
  if(state==PREP && active[ptr])objects[ptr]<={ox,oy,ux,uy,age+9'd1,kind};
 end
 always @(posedge clk)begin
  if(!reset_n || !enable)begin state<=IDLE;bank<=0;valid<=0;complete<=0;clear_addr<=0;active<=0;ptr<=0;alloc<=0;scanned<=0;stamp<=0;wait_frames<=154;scheduler<=0;small_index<=0;second_cycle<=0;pending_count<=0;spawn_total<=0;spawn_index<=0;base_angle<=0;small_base<=0;rng_upper_draws<=0;random_seed<=reset_n ? rng_seed : 16'h1;spawn_small<=0;hit<=0;overflow<=0;missed_frame<=0;end
  else begin
   if(frame_pulse&&state!=IDLE)missed_frame<=1;
   case(state)
    IDLE:if(frame_pulse)begin
     if(complete)begin bank<=~bank;valid<=1;complete<=0;end
     if(wait_frames!=0)wait_frames<=wait_frames-1'b1;
     else begin
      spawn_small<=scheduler==3;pending_count<=scheduler==3?30:96;spawn_total<=scheduler==3?30:96;spawn_index<=0;
      if(scheduler!=3 || small_index==0)begin
       base_angle<=random_angle;
       small_base<=random_angle;
       rng_upper_draws<=random_value[31:0] ^ 32'h80000000;
       random_seed<=random_value[47:32];
      end else begin
       // D advances by 3.883222 radians before quantization.
       base_angle<=(rng_upper_draws + small_index * 32'd2654435717) >> 20;
       small_base<=(rng_upper_draws + small_index * 32'd2654435717) >> 20;
      end
      case(scheduler)
       0,1:begin scheduler<=scheduler+1'b1;wait_frames<=99;end
       2:begin scheduler<=3;small_index<=0;wait_frames<=219;end
       3:begin if(small_index==(second_cycle?3:2))begin scheduler<=0;small_index<=0;second_cycle<=1;wait_frames<=139;end else begin small_index<=small_index+1'b1;wait_frames<=9;end end
       default:begin scheduler<=0;wait_frames<=99;end
      endcase
     end
     clear_addr<=0;ptr<=0;hit<=0;state<=CLEAR;
    end
    CLEAR:if(clear_addr==43007)begin clear_addr<=0;state<=pending_count!=0?SPAWN_PREP:FETCH;end else clear_addr<=clear_addr+1'b1;
    SPAWN_PREP:state<=SPAWN_WAIT;
    SPAWN_WAIT:if(cordic_done)begin spawn_ux<=cordic_cos;spawn_uy<=cordic_sin;state<=SPAWN;end
    SPAWN:if(!active[alloc])begin active[alloc]<=1;alloc<=alloc+1'b1;scanned<=0;spawn_index<=spawn_index+1'b1;pending_count<=pending_count-1'b1;if(pending_count==1)state<=FETCH;else state<=SPAWN_PREP;end
      else if(scanned==N-1)begin overflow<=1;pending_count<=0;state<=FETCH;end else begin alloc<=alloc+1'b1;scanned<=scanned+1'b1;end
    FETCH:begin if(!active[ptr])begin if(ptr==N-1)begin state<=IDLE;complete<=1;end else ptr<=ptr+1'b1;end else state<=TRACE;end
    TRACE:state<=PREP;
    PREP:begin
      xq<=center_x;yq<=center_y;lenq<=length_q;stamp<=0;
      if(age==511 || should_cull)active[ptr]<=0;
      else if(length_q==0 && age>=8 && !player_invincible && bullet_hit)begin hit<=1;active[ptr]<=0;end
      state<=DRAW;
    end
    DRAW:begin
     if(beam_contact)hit<=1;
     if(last_stamp)begin stamp<=0;if(ptr==N-1)begin state<=IDLE;complete<=1;end else begin ptr<=ptr+1'b1;state<=FETCH;end end
     else if(birth && stamp[5:0]==birth_cells-1)stamp<={(stamp[11:6]+6'd1),6'd0};
     else stamp<=stamp+1'b1;
    end
    default:state<=IDLE;
   endcase
  end
 end
endmodule
