`timescale 1ns / 1ps
// Third spell, Easy. A private half-resolution double buffer allows many
// simultaneous bullets without increasing the existing phases' GPU workload.
module boss_card7_engine #(parameter BULLETS=1024)(
 input wire clk, reset_n, enable, frame_pulse,
 input wire [9:0] boss_x,boss_y,player_x,player_y,scan_x,scan_y,
 input wire [6:0] player_fx,player_fy,
 input wire [9:0] boss_hp, input wire player_invincible,
 output wire draw, output wire [11:0] color, output reg hit, output reg graze,
 output wire busy, output reg overflow, output reg missed_frame
);
 localparam CW=$clog2(BULLETS);
 localparam [3:0] CLEAR=0,IDLE=1,SPAWN_SELECT=2,SPAWN=3,UPDATE=4,DRAW=5,FETCH=6,
                  SPAWN_STEP=7,SPAWN_ANGLE=8,SPAWN_TRIG=9,SPAWN_PRODUCTS=10,SPAWN_PACK=11, TRIG_LAUNCH_WAIT=12,TRIG_OFFSET_START=13,TRIG_OFFSET_WAIT=14, CHECK_CONTACT=15;
 localparam [4:0] COMMIT_UPDATE=16;
 reg [4:0] state; reg [15:0] clear_addr; reg bank, valid, completed;
 (* ram_style="block" *) reg [3:0] bitmap0[0:43007],bitmap1[0:43007];
 reg [3:0] pixel0,pixel1;
 reg scan_valid_q,scan_bank_q;
 wire [3:0] pixel=scan_valid_q ? (scan_bank_q ? pixel1 : pixel0) : 4'd0;
 wire signed [15:0] sx=$signed({1'b0,scan_x})-16'sd32, sy=$signed({1'b0,scan_y})-16'sd16;
 wire scan_valid=sx>=0 && sx<384 && sy>=0 && sy<448;
 wire [15:0] scan_addr=sy[8:1]*9'd192+sx[8:1];
 assign draw=enable && valid && pixel[3];
 assign color=pixel[2] ? 12'hfff : pixel[1:0]==0 ? 12'hb11 : pixel[1:0]==1 ? 12'h727 : pixel[1:0]==2 ? 12'h02f : 12'h55f;
 assign busy=state!=IDLE;
 reg [BULLETS-1:0] active;
 reg [6:0] graze_clock[0:BULLETS-1];
 reg [5:0] graze_duration[0:BULLETS-1];
 // Positions use Q13 to retain subpixel movement across long trajectories.
 (* ram_style="block" *) reg [102:0] bullet_store[0:BULLETS-1];
 reg [102:0] bullet_q;
 wire signed [26:0] bx,by;
 wire signed [17:0] vx,vy;
 wire [7:0] bullet_age;
 wire [1:0] kind;
 wire [2:0] orientation;
 assign {bx,by,vx,vy,bullet_age,kind,orientation}=bullet_q;
 reg signed [26:0] draw_bx,draw_by;
 reg [CW-1:0] ptr,alloc; reg [CW:0] scanned;
 reg [7:0] stamp; reg [12:0] age; reg [7:0] timer0,timer1,timer2,timer3;
 reg [2:0] enabled_layers; reg [5:0] pending; reg [2:0] group_id;
 reg [5:0] count,index; reg [11:0] base_angle,offset_angle;
 reg [15:0] rng;
 // Same two-step 16-bit generator and output packing as the interpreter.
 function [47:0] random32; input [15:0] seed; reg [15:0] hi,mid,lo,next_seed; begin
  hi=(seed ^ 16'h9630)-16'h6553;mid={hi[13:0],hi[15:14]};
  lo=(mid ^ 16'h9630)-16'h6553;next_seed={lo[13:0],lo[15:14]};
  random32={next_seed,hi,lo};
 end endfunction
 wire [47:0] rand_a=random32(rng),rand_b=random32(rand_a[47:32]);
 wire [15:0] rng_next={rng[14:0],rng[15]^rng[13]^rng[12]^rng[10]};
 // [-9998.0f] maps a signed random value to [-pi,pi).
 wire [11:0] angle_a=rand_a[31:20]^12'h800,angle_b=rand_b[31:20]^12'h800;
 wire gate=age>=93;
 wire start1=gate && !enabled_layers[0] && (boss_hp<=76 || age>1800);
 wire start2=gate && enabled_layers[0] && !enabled_layers[1] && (boss_hp<=48 || age>3600);
 wire start3=gate && enabled_layers[1] && !enabled_layers[2] && (boss_hp<=16 || age>5400);
 wire fire0=gate && timer0==0;
 wire fire1=start1 || (enabled_layers[0] && timer1==0);
 wire fire2=start2 || (enabled_layers[1] && timer2==0);
 wire fire3=start3 || (enabled_layers[2] && timer3==0);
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
 function [255:0] oval_bright; input [2:0] d; begin case(d)
  3'd0: oval_bright=256'h000000000000018001c003c003e003e003e003e003c003c001c0018000000000;
  3'd1: oval_bright=256'h0000000000000000003800f801f003f007e007c00f800f000c00000000000000;
  3'd2: oval_bright=256'h00000000000000000000000007f01ffc1ffc0ff801e000000000000000000000;
  3'd3: oval_bright=256'h00000000000000000e000f8007c007e003f001f000f800780018000000000000;
  3'd4: oval_bright=256'h00000000000000c001c001e001e003e003e003e003e001e001c000c000000000;
  3'd5: oval_bright=256'h00000000000000000018007800f801f003f007e007c00f800e00000000000000;
  3'd6: oval_bright=256'h00000000000000000000000003c00ff81ffc1ffc07f000000000000000000000;
  3'd7: oval_bright=256'h00000000000000000c000f000f8007c007e003f001f000f80038000000000000;
 default: oval_bright=0; endcase end endfunction
 localparam [255:0] CIRCLE_MASK=256'h000000000000000003c007e00ff00ff00ff00ff007e003c00000000000000000;
 localparam [255:0] CIRCLE_BRIGHT=256'h00000000000000000000000003c003c007c003c0000000000000000000000000;
 // A 4096-step turn bounds angular quantization below 0.088 degrees.
 wire [15:0] ring_step=group_id==0 ? (index*4096)/15 :
                        (group_id==1 || group_id==2) ? (index*4096)/7 :
                        (group_id==3 || group_id==4) ? (index*4096)/40 : (index*4096)/24;
 reg [15:0] ring_step_q;
 reg [11:0] launch_angle;
 wire trig_done;
 wire signed [17:0] trig_cos,trig_sin;
 card7_spawn_cordic u_spawn_trig(
  .clk(clk),.start(state==SPAWN_TRIG || state==TRIG_OFFSET_START),
  .angle(state==SPAWN_TRIG ? launch_angle : offset_angle),
  .done(trig_done),.cos_out(trig_cos),.sin_out(trig_sin));
 reg signed [17:0] ux,uy,ox,oy;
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
 wire [2:0] spawn_orientation=launch_angle[11:9]+{2'b0,launch_angle[8]}+3'd2;
 reg signed [26:0] source_x_q,source_y_q,ray_x_q,ray_y_q,off_x_q,off_y_q;
 reg signed [17:0] spawn_vx_q,spawn_vy_q;
 reg [1:0] spawn_kind_q;
 reg [2:0] spawn_orientation_q;
 reg [102:0] spawn_record;
 wire signed [26:0] initial_x=source_x_q+ray_x_q+off_x_q-($signed(spawn_vx_q)<<<2);
 wire signed [26:0] initial_y=source_y_q+ray_y_q+off_y_q-($signed(spawn_vy_q)<<<2);
 always @(posedge clk) begin
  case(state)
   SPAWN_STEP: ring_step_q<=ring_step;
   SPAWN_ANGLE: launch_angle<=base_angle+ring_step_q+(group_id==5 ? 85 : 0);
   TRIG_LAUNCH_WAIT: if(trig_done) begin ux<=trig_cos;uy<=trig_sin;end
   TRIG_OFFSET_WAIT: if(trig_done) begin ox<=trig_cos;oy<=trig_sin;end
   SPAWN_PRODUCTS: begin
    source_x_q<=$signed(source_x)<<<13;source_y_q<=$signed(source_y)<<<13;
    ray_x_q<=ray_x>>>1;ray_y_q<=ray_y>>>1;
    off_x_q<=group_id==5 ? 0 : (off_x>>>1);off_y_q<=group_id==5 ? 0 : (off_y>>>1);
    spawn_vx_q<=spawn_vx;spawn_vy_q<=spawn_vy;
    spawn_kind_q<=spawn_kind;spawn_orientation_q<=spawn_orientation;
   end
   SPAWN_PACK: spawn_record<={initial_x,initial_y,spawn_vx_q,spawn_vy_q,8'd0,spawn_kind_q,spawn_orientation_q};
   default: begin end
  endcase
 end
 wire signed [15:0] px=($signed(draw_bx)>>>14)-16'sd16-16'sd8+$signed({12'b0,stamp[3:0]});
 wire signed [15:0] py=($signed(draw_by)>>>14)-16'sd8-16'sd8+$signed({12'b0,stamp[7:4]});
 wire pixel_valid=px>=0&&px<192&&py>=0&&py<224;
 wire [15:0] pixel_addr=py[7:0]*9'd192+px[7:0];
 wire [15:0] bitmap_write_addr=state==CLEAR ? clear_addr : pixel_addr;
 wire [255:0] oval=oval_mask(orientation);
 wire signed [5:0] dx=$signed({1'b0,stamp[3:0]})-6'sd8,dy=$signed({1'b0,stamp[7:4]})-6'sd8;
 wire stamp_valid=kind==3 ? oval[stamp] : CIRCLE_MASK[stamp];
 wire [255:0] oval_hi=oval_bright(orientation);
 wire stamp_bright=kind==3 ? oval_hi[stamp] : CIRCLE_BRIGHT[stamp];
 wire [3:0] bitmap_write_data=state==CLEAR ? 4'd0 : {1'b1,stamp_bright,kind};
 wire bitmap_write=state==CLEAR || (state==DRAW && active[ptr] && stamp_valid && pixel_valid);
 wire signed [26:0] step_x=bullet_age<15 ? ($signed(vx)>>>1) :
                             bullet_age==15 ? $signed(vx)+($signed(vx)>>>1) : $signed(vx);
 wire signed [26:0] step_y=bullet_age<15 ? ($signed(vy)>>>1) :
                             bullet_age==15 ? $signed(vy)+($signed(vy)>>>1) : $signed(vy);
 wire signed [26:0] next_x=$signed(bx)+step_x,next_y=$signed(by)+step_y;
 wire signed [15:0] x_int=next_x>>>13,y_int=next_y>>>13;
 wire signed [15:0] player_cx=$signed({1'b0,player_x})+16'sd14,player_cy=$signed({1'b0,player_y})+16'sd23;
 // Source uses circular contact independent of the displayed sprite.
 wire player_contact,player_graze;
 wire signed [19:0] contact_x=$signed(draw_bx)>>>7,contact_y=$signed(draw_by)>>>7;
 player_bullet_collision u_bullet_collision(.bullet_x(contact_x),.bullet_y(contact_y),
  .player_x(player_x),.player_y(player_y),.player_fx(player_fx),.player_fy(player_fy),.radius_kind(kind==3 ? 2'd1 : 2'd0),
  .hit(player_contact),.graze(player_graze));
 wire spawn_write=state==SPAWN && !active[alloc];
 wire update_write=state==COMMIT_UPDATE;
 wire [CW-1:0] bullet_write_addr=spawn_write ? alloc : ptr;
 wire [7:0] next_age=bullet_age==255 ? bullet_age : bullet_age+8'd1;
 wire [102:0] bullet_write_data=spawn_write ? spawn_record :
     {draw_bx,draw_by,vx,vy,next_age,kind,orientation};
 reg cull_q, contact_q;
 always @(posedge clk) begin
  if(state==CHECK_CONTACT) begin
   cull_q<=bullet_age>=5 && (kind==3 ?
     (draw_bx<=27'sd139264 || draw_bx>=27'sd3530752 || draw_by<=-27'sd516096 || draw_by>=27'sd3923968) :
     (draw_bx<=27'sd196608 || draw_bx>=27'sd3473408 || draw_by<=-27'sd458752 || draw_by>=27'sd3866624));
   contact_q<=bullet_age>=8 && !player_invincible && player_contact;
  end
 end
 always @(posedge clk) begin
  if(enable && state==FETCH) bullet_q<=bullet_store[ptr];
  if(enable && reset_n && (spawn_write || update_write))
   bullet_store[bullet_write_addr]<=bullet_write_data;
 end
 always @(posedge clk) begin
  scan_valid_q<=scan_valid;
  scan_bank_q<=bank;
  if(scan_valid && !bank) pixel0<=bitmap0[scan_addr];
  if(scan_valid && bank) pixel1<=bitmap1[scan_addr];
  if(bitmap_write && bank) bitmap0[bitmap_write_addr]<=bitmap_write_data;
  if(bitmap_write && !bank) bitmap1[bitmap_write_addr]<=bitmap_write_data;
 end
 always @(posedge clk or negedge reset_n) begin
  if(!reset_n) begin state<=IDLE;bank<=0;valid<=0;completed<=0;clear_addr<=0;active<=0;ptr<=0;alloc<=0;scanned<=0;stamp<=0;age<=0;timer0<=0;timer1<=0;timer2<=0;timer3<=0;enabled_layers<=0;pending<=0;group_id<=0;count<=1;index<=0;base_angle<=0;offset_angle<=0;rng<=16'h1a2b;hit<=0;graze<=0;overflow<=0;missed_frame<=0;end
  else if(!enable) begin state<=IDLE;bank<=0;valid<=0;completed<=0;clear_addr<=0;active<=0;ptr<=0;alloc<=0;age<=0;timer0<=0;timer1<=0;timer2<=0;timer3<=0;enabled_layers<=0;pending<=0;hit<=0;graze<=0;overflow<=0;missed_frame<=0;rng<=rng_next;end
  else begin
   graze<=0;
   if(state==CHECK_CONTACT && bullet_age>=8 && player_graze) begin
    if(graze_clock[ptr]==0 || graze_clock[ptr]>=60 || (graze_duration[ptr]>=45 && graze_clock[ptr]==30)) begin graze<=1;graze_clock[ptr]<=1;end
    else graze_clock[ptr]<=graze_clock[ptr]+1'b1;
    if(graze_duration[ptr]<45)graze_duration[ptr]<=graze_duration[ptr]+1'b1;
   end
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
      if(pending[0])begin pending[0]<=0;count<=15;base_angle<=1024;end
      else if(pending[1])begin pending[1]<=0;count<=7;base_angle<=angle_a;end
      else if(pending[2])begin pending[2]<=0;count<=7;base_angle<=angle_a;end
      else if(pending[3])begin pending[3]<=0;count<=40;base_angle<=angle_a;end
      else if(pending[4])begin pending[4]<=0;count<=40;base_angle<=angle_a;end
      else begin pending[5]<=0;count<=24;base_angle<=1024;end
      if(pending[0])begin offset_angle<=angle_a;rng<=rand_a[47:32];end
      else if(pending[5] && pending[4:0]==0)begin offset_angle<=0;end
      else begin offset_angle<=angle_b;rng<=rand_b[47:32];end
      index<=0;scanned<=0;state<=SPAWN_STEP;
     end else begin ptr<=0;state<=FETCH;end
    end
    SPAWN_STEP: state<=SPAWN_ANGLE;
    SPAWN_ANGLE: state<=SPAWN_TRIG;
    SPAWN_TRIG: state<=TRIG_LAUNCH_WAIT;
    TRIG_LAUNCH_WAIT: if(trig_done) state<=TRIG_OFFSET_START;
    TRIG_OFFSET_START: state<=TRIG_OFFSET_WAIT;
    TRIG_OFFSET_WAIT: if(trig_done) state<=SPAWN_PRODUCTS;
    SPAWN_PRODUCTS: state<=SPAWN_PACK;
    SPAWN_PACK: state<=SPAWN;
    SPAWN:begin
     if(!active[alloc])begin
      active[alloc]<=1;graze_clock[alloc]<=0;graze_duration[alloc]<=0;
      alloc<=alloc+1'b1;scanned<=0;
      if(index+1>=count)state<=SPAWN_SELECT;
      else begin index<=index+1'b1;state<=SPAWN_STEP;end
     end else if(scanned==BULLETS-1)begin overflow<=1;state<=SPAWN_SELECT;end
     else begin alloc<=alloc+1'b1;scanned<=scanned+1'b1;end
    end
    FETCH: state<=UPDATE;
    UPDATE:begin
     if(active[ptr])begin
      // The birth transform backs up four velocities. For the first
      // 15 frames the spawn animation moves at half speed; the update
      // that completes the animation also performs a full-speed move.
      draw_bx<=next_x;draw_by<=next_y;
      state<=CHECK_CONTACT;
     end else if(ptr==BULLETS-1)begin state<=IDLE;completed<=1;end else begin ptr<=ptr+1'b1;state<=FETCH;end
    end
    CHECK_CONTACT: state<=COMMIT_UPDATE;
    COMMIT_UPDATE: begin
     if(cull_q || contact_q) active[ptr]<=0;
     if(!cull_q && contact_q) hit<=1;
     stamp<=0;state<=DRAW;
    end
    DRAW:if(stamp==255)begin if(ptr==BULLETS-1)begin state<=IDLE;completed<=1;end else begin ptr<=ptr+1'b1;state<=FETCH;end end else stamp<=stamp+1'b1;
    default:state<=IDLE;
   endcase
  end
 end
endmodule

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
