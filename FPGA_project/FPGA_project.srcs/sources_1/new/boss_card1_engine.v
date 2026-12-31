`timescale 1ns/1ps
// Easy BossCard1. Each radial seed owns its own trace; moving laser seeds
// convert to a 14-pixel-wide, up-to-128-pixel-long beam.
module boss_card1_engine #(parameter EXTERNAL_CIRCLE=0,parameter N=512,parameter DDR_VIDEO=0)(output [19:0] check_x,check_y,output [1:0] check_kind,input shared_hit,shared_graze,
 input [15:0] copy_addr,input [19:0] hp_pixel,output [11:0] bullet_copy,output wire shot_written,
 input wire final_mode,miss_clear,
 input wire final_bank,
 input wire [3:0] final_we,
 input wire [67:0] final_addr,
 input wire [11:0] final_data,
 output wire [2:0] final_pixel,
 output [11:0] steer_index,input [31:0] steer_value,
 input wire clk,reset_n,enable,frame_pulse,
 input wire [2:0] external_phase,external_shade,
 input wire external_mode,external_idle,external_pixel_valid,external_highlight,
 input wire [8:0] external_x,external_y,
 output wire external_start,
 input wire [9:0] boss_x,boss_y,player_x,player_y,scan_x,scan_y,
 input wire [6:0] player_fx,player_fy,
 input wire player_invincible,
 input wire [15:0] rng_seed,
 output wire draw,output wire [11:0] color,output wire [1:0] opacity,output reg hit,output reg graze,
 output wire busy,output reg overflow,output reg missed_frame
);
 localparam W=$clog2(N);
 localparam [3:0] IDLE=0,CLEAR=1,SPAWN=2,FETCH=3,TRACE=4,PREP=5,DRAW=6,SPAWN_PREP=7,SPAWN_WAIT=8,CULL_CHECK=9,CULL_APPLY=10,EXTERNAL_WAIT=11,EXTERNAL_DRAW=12,DRAW_DRAIN=13;
 reg previous_external_mode;
 wire layer_active=enable||external_mode;
 reg [2:0] previous_phase;
 always @(posedge clk) previous_phase<=external_phase;
 wire same_mode=external_mode==previous_external_mode && (!external_mode || previous_phase==external_phase);
 reg [3:0] state;reg [15:0] clear_addr;reg bank,valid,complete;
 assign external_start=state==EXTERNAL_WAIT&&external_mode&&external_idle;
 // Three depth-limited banks hold the two display buffers. Keeping each RAM
 // at 32K words lets Vivado map it to BRAM instead of overflowing LUTRAM.
 wire [11:0] bitmap_read_q[0:2];
 reg [1:0] scan_lane_q;
 reg [1:0] scan_bank_q;reg scan_ok;
 wire signed [15:0] sx=$signed({1'b0,scan_x})-16'sd32,sy=$signed({1'b0,scan_y})-16'sd16;
 wire scan_in_bounds=sx>=0&&sx<384&&sy>=0&&sy<448;
 wire [15:0] scan_addr=sy[8:1]*9'd192+sx[8:1];
 wire [11:0] cell_data=DDR_VIDEO ? hp_pixel[11:0] : bitmap_read_q[scan_bank_q];
 wire [2:0] full_pixel=cell_data[3*scan_lane_q +: 3];
 // Zero is transparent. Other indices select an outline, fill, or highlight.
 assign draw=layer_active&&same_mode&&valid&&scan_ok&&(full_pixel!=0);
 assign opacity=2'd3;
 // Three levels per hue give the laser a soft edge and white centre.
 // Palette families follow the original first nonspell, red scatter and blue rings.
 function [11:0] orb_color(input [2:0] phase,input [2:0] level);
  begin
   case(phase)
    1: case(level)
     1:orb_color=12'h157;2:orb_color=12'h289;3:orb_color=12'h3bc;4:orb_color=12'h6de;
     5:orb_color=12'h9ef;6:orb_color=12'hcff;default:orb_color=12'hfff;
    endcase
    4: case(level)
     1:orb_color=12'h911;2:orb_color=12'hd12;3:orb_color=12'hf22;4:orb_color=12'hf55;
     5:orb_color=12'hfaa;6:orb_color=12'hfdd;default:orb_color=12'hfff;
    endcase
    default: case(level)
     1:orb_color=12'h128;2:orb_color=12'h24d;3:orb_color=12'h36f;4:orb_color=12'h69f;
     5:orb_color=12'haef;6:orb_color=12'hdef;default:orb_color=12'hfff;
    endcase
   endcase
  end
 endfunction
 assign color=external_mode ? orb_color(external_phase,full_pixel) :
   full_pixel==1 ? 12'h126 : full_pixel==2 ? 12'h68f : full_pixel==3 ? 12'hfff :
   full_pixel==4 ? 12'h711 : full_pixel==5 ? 12'hf88 : 12'hfff;
 assign busy=state!=IDLE;
 reg [N-1:0] active;
 reg [6:0] graze_clock[0:N-1];
 reg [5:0] graze_duration[0:N-1];
 reg [1:0] laser_graze_age[0:N-1];
 // Q6 origin, Q14 unit vector, phase age and trace kind.
 // Split object fields across BRAM-sized words; a single 85-bit word is wider
 // than one RAMB36 port and Vivado otherwise expands it into LUTRAM.
 (* ram_style="block" *) reg [39:0] objects_xy[0:N-1];
 (* ram_style="block" *) reg [33:0] objects_dir[0:N-1];
 (* ram_style="block" *) reg [10:0] objects_meta[0:N-1];
 reg [39:0] obj_xy;reg [33:0] obj_dir;reg [10:0] obj_meta;
 wire signed [19:0] ox,oy;wire signed [16:0] ux,uy;wire [8:0] age;wire [1:0] kind;
 assign {ox,oy}=obj_xy;assign {ux,uy}=obj_dir;assign {age,kind}=obj_meta;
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
 reg [11:0] stamp;reg beam_tip;reg [8:0] wait_frames;reg [2:0] scheduler;reg [2:0] small_index;reg second_cycle;
 reg cull_q,hit_q,hit_enable_q;
 reg signed [19:0] hit_center_x_q,hit_center_y_q;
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
 steering_client u_card1_cordic(.clk(clk),.reset_n(reset_n),.index(steer_index),.cached(steer_value),.start(state==SPAWN_PREP),.angle(angle),
      .done(cordic_done),.cos_out(cordic_cos),.sin_out(cordic_sin));
 wire signed [19:0] spawn_ox=$signed({1'b0,boss_x,6'b0}),spawn_oy=$signed({1'b0,boss_y,6'b0});
 wire [1:0] spawn_kind={spawn_small,spawn_index[0]};
 // One synchronous read and one mutually exclusive write port let Vivado map
 // the per-object state into BRAM instead of a 512-way register mux network.
 wire object_spawn_write=(state==SPAWN)&&!active[alloc];
 wire object_update_write=(state==PREP)&&active[ptr];
 wire object_write=object_spawn_write||object_update_write;
 wire [W-1:0] object_write_address=object_spawn_write?alloc:ptr;
 wire [39:0] object_write_xy=object_spawn_write?{spawn_ox,spawn_oy}:{ox,oy};
 wire [33:0] object_write_dir=object_spawn_write?{spawn_ux,spawn_uy}:{ux,uy};
 wire [10:0] object_write_meta=object_spawn_write?{9'd0,spawn_kind}:{age+9'd1,kind};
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
 wire [6:0] segment=stamp[10:4];wire [3:0] cross_idx=stamp[3:0];
wire signed [8:0] along=beam?$signed({2'b0,segment}):0;
wire signed [4:0] lateral=beam?($signed({1'b0,cross_idx})-5'sd7):0;
wire signed [25:0] rx_along=$signed(ux)*$signed(along);
wire signed [21:0] rx_lateral=$signed(uy)*$signed(lateral);
wire signed [25:0] ry_along=$signed(uy)*$signed(along);
wire signed [21:0] ry_lateral=$signed(ux)*$signed(lateral);
wire signed [25:0] rx=$signed(rx_along)+$signed(rx_lateral);
wire signed [25:0] ry=$signed(ry_along)-$signed(ry_lateral);
 // Moving-laser tip sprites 461/463, sampled from bullet3.png.
 localparam [255:0] TIP_RED_VISIBLE=256'h00000000000003c007f00ff81ff81ff81ff81ff80ff80ff003c0000000000000;
 localparam [255:0] TIP_RED_MID=256'h000000000000000003c007f00ff00ff80ff80ff007f003e00000000000000000;
 localparam [255:0] TIP_RED_CORE=256'h000000000000000000000000000001c001c00000000000000000000000000000;
 localparam [255:0] TIP_BLUE_VISIBLE=256'h00000000000003c007f00ff81ff81ff81ff81ff80ff80ff003c0000000000000;
 localparam [255:0] TIP_BLUE_MID=256'h000000000000000003c007f00ff00ff80ff80ff007f003e00000000000000000;
 localparam [255:0] TIP_BLUE_CORE=256'h000000000000000000000000018003c003c00180000000000000000000000000;
 wire tip_visible=kind[1] ? TIP_RED_VISIBLE[stamp[7:0]] : TIP_BLUE_VISIBLE[stamp[7:0]];
 wire tip_mid=kind[1] ? TIP_RED_MID[stamp[7:0]] : TIP_BLUE_MID[stamp[7:0]];
 wire tip_core=kind[1] ? TIP_RED_CORE[stamp[7:0]] : TIP_BLUE_CORE[stamp[7:0]];
 wire signed [33:0] tip_offset_x=$signed(ux)*$signed({1'b0,lenq});
 wire signed [33:0] tip_offset_y=$signed(uy)*$signed({1'b0,lenq});
 wire signed [15:0] dx=beam_tip ? (($signed(tip_offset_x)>>>20)+(($signed({1'b0,stamp[3:0]})-16'sd8)<<<1)) : beam ? ($signed(rx)>>>14) : birth ? (($signed({1'b0,stamp[5:0]})-$signed({1'b0,birth_cells>>1}))*2) : ($signed({1'b0,stamp[3:0]})-16'sd8);
 wire signed [15:0] dy=beam_tip ? (($signed(tip_offset_y)>>>20)+(($signed({1'b0,stamp[7:4]})-16'sd8)<<<1)) : beam ? ($signed(ry)>>>14) : birth ? (($signed({1'b0,stamp[11:6]})-$signed({1'b0,birth_cells>>1}))*2) : ($signed({1'b0,stamp[7:4]})-16'sd8);
 wire signed [15:0] px=($signed(xq)>>>6)-16'sd32+dx;
 wire signed [15:0] py=($signed(yq)>>>6)-16'sd16+dy;
 wire pixel_ok=px>=0&&px<384&&py>=0&&py<448;
wire [15:0] py_half=py[15:1];
wire [15:0] row_base=(py_half+(py_half<<1))<<6;
wire [15:0] write_addr=row_base+(px>>>1);
 // Type-5 color-6 texture coverage and white core; color-2 uses the same shape.
 localparam [255:0] ORB_MASK=256'h07e01ff83ffc7ffe7ffeffffffffffffffffffffffff7ffe7ffe3ffc1ff807e0;
 localparam [255:0] ORB_HIGHLIGHT=256'h00000000000001c007e00ff01ff81ff81ff81ff01ff007e00380000000000000;
 // Sprite 134 (blue) and 130 (red), sampled from bullet1.png.
 // Preserve transparent sides and the lengthwise taper at both ends.
 localparam [195:0] LASER_BLUE_VISIBLE=196'h07803f00fc03f80fe03f80fe03f80fe03f80fe03f00fc01e0;
 localparam [195:0] LASER_BLUE_MID=196'h03001e00fc03f00fe03f80fe03f80fe03f80fc03f007800c0;
 localparam [195:0] LASER_BLUE_CORE=196'h000000003001c007803f00fc03f00fc03f007800c00200000;
 localparam [195:0] LASER_RED_VISIBLE=196'h07803f00fc03f80fe03f80fe03f80fe03f80fe03f00fc01e0;
 localparam [195:0] LASER_RED_MID=196'h03001e00fc03f00fe03f80fe03f80fe03f80fc03f007800c0;
 localparam [195:0] LASER_RED_CORE=196'h000000003001c007803f00fc03f00fc03f007800c00000000;
 function [3:0] laser_row;
  input [6:0] position;
  input [7:0] length;
  integer q;
  reg [11:0] scaled;
  begin
   scaled=position*14;laser_row=0;
   if(length!=0)for(q=1;q<14;q=q+1)
    if(scaled >= length*q) laser_row=q;
  end
 endfunction
 wire [7:0] laser_length_pixels=lenq[13:6];
 wire [3:0] texture_row=laser_row(segment,laser_length_pixels);
 wire [7:0] texture_index=texture_row*14+cross_idx;
 wire laser_tex_visible=kind[1] ? LASER_RED_VISIBLE[texture_index] : LASER_BLUE_VISIBLE[texture_index];
 wire laser_tex_mid=kind[1] ? LASER_RED_MID[texture_index] : LASER_BLUE_MID[texture_index];
 wire laser_tex_core=kind[1] ? LASER_RED_CORE[texture_index] : LASER_BLUE_CORE[texture_index];
 wire highlight=beam_tip ? tip_core : beam ? laser_tex_core :
                       (birth ? age>=10 : ORB_HIGHLIGHT[stamp[7:0]]);
 wire visible=beam_tip ? (age>=80 && tip_visible) : beam?(segment < (lenq>>>6) && cross_idx<14 && laser_tex_visible):
                (birth ? age>=2 : ORB_MASK[stamp[7:0]]);
 wire [11:0] end_stamp=beam ? 12'd2047 : 12'd255;
 wire last_stamp=beam_tip ? stamp==12'd255 : beam ? (segment==127 && cross_idx==13) : birth ? (stamp[5:0]==birth_cells-1 && stamp[11:6]==birth_cells-1) : stamp==end_stamp;
 wire [10:0] pcx={1'b0,player_x}+11'd14,pcy={1'b0,player_y}+11'd23;
 wire bullet_hit_q, bullet_graze_q;
 assign check_x=hit_center_x_q;assign check_y=hit_center_y_q;assign check_kind=2'd0;
 generate if(EXTERNAL_CIRCLE) begin: external_test
   assign bullet_hit_q=shared_hit;
   assign bullet_graze_q=shared_graze;
 end else begin: standalone_test
   player_bullet_collision local_circle(.bullet_x(check_x),.bullet_y(check_y),
     .player_x(player_x),.player_y(player_y),.player_fx(player_fx),.player_fy(player_fy),
     .radius_kind(check_kind),.hit(bullet_hit_q),.graze(bullet_graze_q));
 end endgenerate

 // ins_610 sets width 14 and a moving-laser collision flag of 1.
 // The reference trims 10% from each end and uses a 7px hit width.
 // The default player laser half-size is 1px.
 wire signed [27:0] beam_player_dx=$signed({1'b0,pcx,player_fx})-($signed(xq)<<<1);
 wire signed [27:0] beam_player_dy=$signed({1'b0,pcy,player_fy})-($signed(yq)<<<1);
 wire signed [46:0] beam_dot_x=$signed(beam_player_dx)*$signed(ux);
 wire signed [46:0] beam_dot_y=$signed(beam_player_dy)*$signed(uy);
 wire signed [46:0] beam_cross_x=$signed(beam_player_dx)*$signed(uy);
 wire signed [46:0] beam_cross_y=$signed(beam_player_dy)*$signed(ux);
 wire signed [21:0] beam_along=(beam_dot_x+beam_dot_y)>>>14;
 wire signed [21:0] beam_side=(beam_cross_y-beam_cross_x)>>>14;
 wire signed [20:0] beam_trim=lenq/10;
 wire beam_overlap=active[ptr] && beam && lenq>14'd1024 &&
   beam_along>=(beam_trim<<<1)-96 && beam_along<=($signed({1'b0,lenq,1'b0})-(beam_trim<<<1)+96) &&
   beam_side>=-544 && beam_side<=544;
 wire beam_contact=beam_overlap && !player_invincible;
 wire beam_graze=active[ptr] && beam && lenq>14'd1024 && !beam_overlap &&
   beam_along>=(beam_trim<<<1)-2048 && beam_along<=($signed({1'b0,lenq,1'b0})-(beam_trim<<<1)+2048) &&
   beam_side>=-2496 && beam_side<=2496;

// The scan buffer is either address 0 or 43008 in a virtual 17-bit space.
// Split that mapping explicitly: a variable 17-bit base addition on the pixel
// path was expensive, and the 43,008-word buffer crosses the 32K BRAM boundary.
wire scan_second_half=scan_addr>=16'd22528;
wire [14:0] bitmap_second_offset_lo=scan_addr[14:0]+15'd10240;
wire [14:0] bitmap_second_offset_hi=scan_addr[14:0]-15'd22528;
wire display_bank=final_mode ? final_bank : bank;
assign final_pixel=scan_ok ? full_pixel : 0;
wire [14:0] bitmap_scan_read_address=display_bank ?
    (scan_second_half ? bitmap_second_offset_hi : bitmap_second_offset_lo) : scan_addr[14:0];
wire [1:0] bitmap_scan_bank=display_bank ? (scan_second_half ? 2'd2 : 2'd1) :
                                      (scan_addr[15] ? 2'd1 : 2'd0);
 wire [16:0] bitmap_render_base=bank?17'd0:17'd43008;
 wire [16:0] bitmap_clear_address=bitmap_render_base+clear_addr;
 wire [15:0] external_row={8'd0,external_y[8:1]};
 wire [15:0] external_addr=((external_row+(external_row<<1))<<6)+{8'd0,external_x[8:1]};
 reg [15:0] draw_offset_q;
 reg [16:0] draw_base_q;
 reg [11:0] draw_data_q;
 reg [3:0] draw_lanes_q;
 reg draw_valid_q;
 wire [16:0] bitmap_draw_address=draw_base_q+draw_offset_q;
 // A full-resolution stamp writes just one of the four pixels in a cell.
 wire [2:0] base_color=kind[1] ? 3'd4 : 3'd1;
 wire [3:0] orb_x=stamp[3:0],orb_y=stamp[7:4];
 wire orb_rim=orb_x==0 || orb_y==0 || orb_x==15 || orb_y==15 ||
             !ORB_MASK[stamp[7:0]-8'd1] || !ORB_MASK[stamp[7:0]+8'd1] ||
             !ORB_MASK[stamp[7:0]-8'd16] || !ORB_MASK[stamp[7:0]+8'd16];
 wire [2:0] spell_palette_index=beam_tip ? (tip_core ? base_color+2'd2 : tip_mid ? base_color+1'b1 : base_color) : beam ?
     (laser_tex_core ? base_color+2'd2 : laser_tex_mid ? base_color+1'b1 : base_color) :
     (highlight ? base_color+2'd2 : !birth && orb_rim ? base_color : base_color+1'b1);
 wire [2:0] palette_index=external_mode ? external_shade : spell_palette_index;
 // Individual samples for the four pixels of an enlarged birth/tip cell.
 wire [11:0] bitmap_write_data;
 wire [3:0] enlarged_coverage;
 genvar sub;
 generate for(sub=0;sub<4;sub=sub+1)begin: sprite_samples
   localparam [1:0] L=sub;
   wire [19:0] u= birth_ux_num + (L[0] ? (birth_recip>>1) : 0);
   wire [19:0] v= birth_uy_num + (L[1] ? (birth_recip>>1) : 0);
   wire [7:0] uv={v[15:12],u[15:12]};
   wire [7:0] tip_h=stamp[7:0]+(L[0]?8'd1:8'hff);
   wire [7:0] tip_v=stamp[7:0]+(L[1]?8'd16:8'hf0);
   wire tip_edge=TIP_RED_VISIBLE[tip_h] || TIP_RED_VISIBLE[tip_v];
   wire [255:0] tip_hot=kind[1] ? TIP_RED_CORE : TIP_BLUE_CORE;
   wire hot=tip_core && (tip_hot[tip_h] || tip_hot[tip_v]);
   wire mid=tip_mid && (TIP_RED_MID[tip_h] || TIP_RED_MID[tip_v]);
   wire [2:0] tip_tone=hot ? base_color+2'd2 : mid ? base_color+1'b1 : base_color;
   assign enlarged_coverage[sub]=beam_tip ? tip_edge : birth_mask[uv];
   assign bitmap_write_data[3*sub+:3]=(!external_mode && beam_tip) ? tip_tone : palette_index;
 end endgenerate
 // Beam samples are one logical pixel apart. Include the two orthogonal
 // neighbours within the same 2x2 cell to close diagonal raster gaps.
 wire [1:0] lane={py[0],px[0]};
 wire [3:0] beam_lanes=(4'b0001<<lane) | (4'b0001<<(lane^2'd1)) | (4'b0001<<(lane^2'd2));
 wire [3:0] bitmap_write_lanes=external_mode ?
     (4'b0001 << {external_y[0],external_x[0]}) :
     (birth || beam_tip ? enlarged_coverage : beam ? beam_lanes : (4'b0001 << lane));
 wire bitmap_draw_valid=layer_active&&same_mode&&
   (external_mode ? (state==EXTERNAL_DRAW&&external_pixel_valid) :
                    (state==DRAW&&active[ptr]&&visible&&pixel_ok));
reg bitmap_draw_valid_q;
reg [16:0] bitmap_draw_address_q;
reg [11:0] bitmap_write_data_q;
reg [3:0] bitmap_write_lanes_q;
reg [1:0] bitmap_draw_bank_q;
always @(posedge clk)begin
 draw_offset_q<=external_mode?external_addr:write_addr;
 draw_base_q<=bitmap_render_base;
 draw_data_q<=bitmap_write_data;
 draw_lanes_q<=bitmap_write_lanes;
 draw_valid_q<=reset_n&&bitmap_draw_valid;
 bitmap_draw_valid_q<=reset_n&&draw_valid_q;
 // The registered valid bit gates BRAM writes independently of the payload.
 bitmap_draw_address_q<=bitmap_draw_address;
 bitmap_write_data_q<=draw_data_q;
 bitmap_write_lanes_q<=draw_lanes_q;
 bitmap_draw_bank_q<=bitmap_draw_address[16:15];
end
 genvar bitmap_bank,bitmap_lane;
 generate if(DDR_VIDEO)begin: single_render
  for(bitmap_lane=0;bitmap_lane<4;bitmap_lane=bitmap_lane+1)begin: lane
   wire [16:0] fa=final_addr[17*bitmap_lane+:17];
   wire [16:0] wa=final_mode ? fa : state==CLEAR ? bitmap_clear_address : bitmap_draw_address_q;
   wire [15:0] local_addr=wa>=43008 ? wa-43008 : wa;
   wire we=final_mode ? final_we[bitmap_lane] : state==CLEAR || (bitmap_draw_valid_q && bitmap_write_lanes_q[bitmap_lane]);
   wire [2:0] wd=final_mode ? final_data[3*bitmap_lane+:3] : state==CLEAR ? 0 : bitmap_write_data_q[3*bitmap_lane+:3];
   (* ram_style="block" *) reg [2:0] scratch[0:43007];
   reg [2:0] out_q;
   always @(posedge clk)begin
    if(we)scratch[local_addr]<=wd;
    out_q<=scratch[copy_addr];
   end
   assign bullet_copy[3*bitmap_lane+:3]=out_q;
  end
 end else for(bitmap_bank=0;bitmap_bank<3;bitmap_bank=bitmap_bank+1)begin: g_card1_bitmap_bank
  localparam [1:0] BANK_ID=bitmap_bank;
  wire clear_bank=(state==CLEAR)&&(bitmap_clear_address[16:15]==BANK_ID);
  wire draw_bank=bitmap_draw_valid_q&&(state!=CLEAR)&&
                 (bitmap_draw_bank_q==BANK_ID);
  for(bitmap_lane=0;bitmap_lane<4;bitmap_lane=bitmap_lane+1)begin: g_pixel_lane
  wire [16:0] faddr=final_addr[17*bitmap_lane+:17];
  wire bank_write=final_mode ? (final_we[bitmap_lane] && faddr[16:15]==BANK_ID) :
                   clear_bank||(draw_bank&&bitmap_write_lanes_q[bitmap_lane]);
  wire [2:0] bank_write_data=final_mode ? final_data[3*bitmap_lane+:3] :
                   clear_bank?3'b0:bitmap_write_data_q[3*bitmap_lane +: 3];
  wire [16:0] bank_write_address=final_mode ? faddr : clear_bank?bitmap_clear_address:bitmap_draw_address_q;
  xpm_memory_sdpram #(
   .ADDR_WIDTH_A(15),.ADDR_WIDTH_B(15),.AUTO_SLEEP_TIME(0),
   .BYTE_WRITE_WIDTH_A(3),.CASCADE_HEIGHT(0),.CLOCKING_MODE("common_clock"),
   .ECC_MODE("no_ecc"),.MEMORY_INIT_FILE("none"),.MEMORY_INIT_PARAM("0"),
   .MEMORY_OPTIMIZATION("true"),.MEMORY_PRIMITIVE("block"),.MEMORY_SIZE(98304),
   .MESSAGE_CONTROL(0),.READ_DATA_WIDTH_B(3),.READ_LATENCY_B(1),
   .READ_RESET_VALUE_B("0"),.RST_MODE_A("SYNC"),.RST_MODE_B("SYNC"),
   .SIM_ASSERT_CHK(0),.USE_EMBEDDED_CONSTRAINT(0),.USE_MEM_INIT(0),
   .WAKEUP_TIME("disable_sleep"),.WRITE_DATA_WIDTH_A(3),.WRITE_MODE_B("read_first")
  ) bitmap_ram(
   .dbiterrb(),.doutb(bitmap_read_q[bitmap_bank][3*bitmap_lane +: 3]),.sbiterrb(),
   .addra(bank_write_address[14:0]),
   // Use the low address bits of the selected frame buffer, including its
   // base offset. Feeding scan_addr alone reads the wrong half-buffer after
   // the first bank swap (the 43,008-word buffer crosses a 32K BRAM bank).
   .addrb(bitmap_scan_read_address),.clka(clk),.clkb(clk),.dina(bank_write_data),
   .ena(bank_write),.enb(1'b1),.injectdbiterra(1'b0),.injectsbiterra(1'b0),
   .regceb(1'b1),.rstb(1'b0),.sleep(1'b0),.wea(1'b1)
  );
 end end endgenerate
 always @(posedge clk)begin
  scan_bank_q<=bitmap_scan_bank;
  scan_ok<=scan_in_bounds;
  scan_lane_q<={sy[0],sx[0]};
  if(state==FETCH)begin
   obj_xy<=objects_xy[ptr];obj_dir<=objects_dir[ptr];obj_meta<=objects_meta[ptr];
  end
  if(object_write)begin
   objects_xy[object_write_address]<=object_write_xy;
   objects_dir[object_write_address]<=object_write_dir;
   objects_meta[object_write_address]<=object_write_meta;
  end
  if(state==TRACE)trace_q<=trajectory[{kind,age}];
 end
 always @(posedge clk)begin
  previous_external_mode<=reset_n&&external_mode;
  if(!reset_n || !layer_active || !same_mode)begin state<=IDLE;bank<=0;valid<=0;complete<=0;clear_addr<=0;active<=0;ptr<=0;alloc<=0;scanned<=0;stamp<=0;wait_frames<=154;scheduler<=0;small_index<=0;second_cycle<=0;pending_count<=0;spawn_total<=0;spawn_index<=0;base_angle<=0;small_base<=0;rng_upper_draws<=0;random_seed<=reset_n ? rng_seed : 16'h1;spawn_small<=0;beam_tip<=0;hit<=0;graze<=0;overflow<=0;missed_frame<=0;end
  else if(miss_clear)begin
   state<=IDLE;active<=0;valid<=0;complete<=0;pending_count<=0;hit<=0;graze<=0;
  end else begin
   graze<=0;
   if(frame_pulse&&state!=IDLE)missed_frame<=1;
   case(state)
    IDLE:if(frame_pulse)begin
     if(complete)begin bank<=~bank;valid<=1;complete<=0;end
     if(external_mode) begin
      pending_count<=0;
     end else if(wait_frames!=0)wait_frames<=wait_frames-1'b1;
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
    CLEAR:if(clear_addr==43007)begin clear_addr<=0;state<=external_mode?EXTERNAL_WAIT:(pending_count!=0?SPAWN_PREP:FETCH);end else clear_addr<=clear_addr+1'b1;
    EXTERNAL_WAIT:if(external_start)state<=EXTERNAL_DRAW;
    EXTERNAL_DRAW:if(external_idle)state<=DRAW_DRAIN;
    SPAWN_PREP:state<=SPAWN_WAIT;
    SPAWN_WAIT:if(cordic_done)begin spawn_ux<=cordic_cos;spawn_uy<=cordic_sin;state<=SPAWN;end
    SPAWN:if(!active[alloc])begin active[alloc]<=1;graze_clock[alloc]<=0;graze_duration[alloc]<=0;laser_graze_age[alloc]<=0;alloc<=alloc+1'b1;scanned<=0;spawn_index<=spawn_index+1'b1;pending_count<=pending_count-1'b1;if(pending_count==1)state<=FETCH;else state<=SPAWN_PREP;end
      else if(scanned==N-1)begin overflow<=1;pending_count<=0;state<=FETCH;end else begin alloc<=alloc+1'b1;scanned<=scanned+1'b1;end
    FETCH:begin if(!active[ptr])begin if(ptr==N-1)begin state<=IDLE;complete<=1;end else ptr<=ptr+1'b1;end else state<=TRACE;end
    TRACE:state<=PREP;
    PREP:begin
      xq<=center_x;yq<=center_y;lenq<=length_q;stamp<=0;beam_tip<=0;
      cull_q<=age==511 || should_cull;
      hit_enable_q<=length_q==0 && age>=8 && !player_invincible;
      hit_center_x_q<=center_x;hit_center_y_q<=center_y;
      state<=CULL_CHECK;
    end
    CULL_CHECK:begin
      hit_q<=hit_enable_q&&bullet_hit_q;
      if(length_q==0 && age>=8 && bullet_graze_q) begin
       if(graze_clock[ptr]==0 || graze_clock[ptr]>=60 || (graze_duration[ptr]>=45 && graze_clock[ptr]==30)) begin graze<=1;graze_clock[ptr]<=1;end
       else graze_clock[ptr]<=graze_clock[ptr]+1'b1;
       if(graze_duration[ptr]<45)graze_duration[ptr]<=graze_duration[ptr]+1'b1;
      end
      state<=CULL_APPLY;
    end
    CULL_APPLY:begin
      if(cull_q||hit_q)active[ptr]<=0;
      if(hit_q)hit<=1;
      state<=DRAW;
    end
    DRAW:begin
     if(beam_contact)hit<=1;
     if(stamp==0 && !beam_tip && beam_graze)begin
      if(laser_graze_age[ptr]==0)graze<=1;
      laser_graze_age[ptr]<=laser_graze_age[ptr]==2 ? 0 : laser_graze_age[ptr]+1'b1;
     end
     if(last_stamp)begin
      stamp<=0;
      if(beam && !beam_tip)beam_tip<=1;
      else begin beam_tip<=0;if(ptr==N-1)begin state<=DRAW_DRAIN;end else begin ptr<=ptr+1'b1;state<=FETCH;end end
     end
     else if(beam && !beam_tip && cross_idx==13)stamp<={stamp[11:4]+1'b1,4'b0};
     else if(birth && stamp[5:0]==birth_cells-1)stamp<={(stamp[11:6]+6'd1),6'd0};
     else stamp<=stamp+1'b1;
    end
    DRAW_DRAIN:begin state<=IDLE;complete<=1;end
    default:state<=IDLE;
   endcase
  end
 end
 assign shot_written=object_spawn_write && enable && !miss_clear;
endmodule
