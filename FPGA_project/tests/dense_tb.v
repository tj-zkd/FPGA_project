`timescale 1ns/1ps
module dense_tb;
 reg clk=0,rst=0,frame=0,clear=0;
 reg [2:0] phase=5;
 always #5 clk=~clk;
 reg [9:0] x=0,y=0;
 wire start,idle,valid,hi,draw,busy,missed;
 wire [8:0] sx,sy;
 wire [2:0] level;
 wire [11:0] color;
 gpu_bullet_manager #(.N_BULLETS(512)) g(.i_clk_25M(clk),.i_rst_n(rst),.i_clear(clear),
 .i_frame_pulse(start),.i_cur_x(x),.i_cur_y(y),.i_player_x(10'd220),.i_player_y(10'd380),
 .i_player_fx(7'd0),.i_player_fy(7'd0),.i_player_inv(1'b1),.i_fire_en(1'b1),
 .i_pattern_phase(phase),.i_boss_x(10'd224),.i_boss_y(10'd100),.i_vx_raw(16'd0),.i_vy_raw(16'd0),
 .i_card2_scatter_valid(6'h3f),.i_card2_scatter_x({6{20'd14336}}),.i_card2_scatter_y({6{20'd12800}}),.i_card2_scatter_side(12'd0),
 .o_render_idle(idle),.o_stamp_valid(valid),.o_stamp_x(sx),.o_stamp_y(sy),.o_stamp_highlight(hi),.o_stamp_shade(level));
 boss_card1_engine c(.clk(clk),.reset_n(rst),.enable(1'b0),.frame_pulse(frame),.miss_clear(clear),
 .final_mode(1'b0),.final_we(4'd0),.final_addr(68'd0),.final_data(12'd0),.final_bank(1'b0),
 .external_mode(1'b1),.external_phase(phase),.external_idle(idle),.external_pixel_valid(valid),.external_highlight(hi),
 .external_x(sx),.external_y(sy),.external_shade(level),.external_start(start),.scan_x(x),.scan_y(y),
 .draw(draw),.color(color),.busy(busy),.missed_frame(missed),.rng_seed(16'd1));
 reg [146:0] record;
 reg [19:0] cx,cy;
 integer i,j,k,cycles,visible,n;
 reg [6:0] tones;
 localparam [255:0] mask=256'h07e01ff83ffc7ffe7ffeffffffffffffffffffffffff7ffe7ffe3ffc1ff807e0;
 task pulse;begin frame=1;@(negedge clk);frame=0;end endtask
 task finish_frame;begin
  cycles=0;while(busy)begin @(negedge clk);cycles=cycles+1;if(cycles>420000)$fatal(1,"frame budget");end
  if(missed||!c.complete)$fatal(1,"incomplete frame");
 end endtask
 integer painted;
 always @(posedge clk)begin
   if(frame)painted<=0;
   else if(valid)painted<=painted+1;
 end
 task burst(input [2:0] id,input integer timer,input integer expected);begin
  phase=id;repeat(4)@(negedge clk);g.pattern_timer=timer;
  pulse;finish_frame;
  n=0;for(i=0;i<512;i=i+1)if(g.b_act[i])n=n+1;
  $display("phase %d active %d painted %d",id,n,painted);
  if(n!=expected || painted==0)$fatal(1,"spawn/render failure");
 end endtask
 initial begin
  repeat(4)@(negedge clk);rst=1;repeat(4)@(negedge clk);
  g.b_act={512{1'b1}};
  for(i=0;i<512;i=i+1)begin
   cx=(41+(i%22)*17)*64;cy=(25+(i/22)*18)*64;
   record={cx,cy,18'd0,18'd0,2'd0,8'd0,17'd0,17'd0,17'd0,10'd9};
   g.bullet_ram_lane[0].memory[i]=record[31:0];
   g.bullet_ram_lane[1].memory[i]=record[63:32];
   g.bullet_ram_lane[2].memory[i]=record[95:64];
   g.bullet_ram_lane[3].memory[i]=record[127:96];
   g.bullet_ram_lane[4].memory[i]=record[146:128];
  end
  pulse;finish_frame;
  $display("512 active bullets rendered in %d clocks",cycles);
  if(draw!==0)$fatal(1,"front buffer exposed before swap");
  pulse;visible=0;tones=0;
  // Check every texel while the back buffer is cleared and repainted.
  for(i=0;i<512;i=i+1)for(k=0;k<256;k=k+1)begin
   x=33+(i%22)*17+k%16;y=17+(i/22)*18+k/16;
   @(negedge clk);
   if(draw!==mask[k])$fatal(1,"hole or opaque margin, slot %d pixel %d",i,k);
   if(draw)begin
    if(color===0 || ^color===1'bx)$fatal(1,"black or unknown color");
    visible=visible+1;tones[c.full_pixel-1]=1;
   end
  end
  if(tones!==127)$fatal(1,"missing shades");
  finish_frame;pulse;
  x=41+(511%22)*17;y=25+(511/22)*18;@(negedge clk);
  if(!draw)$fatal(1,"last bullet missing after second swap");
  clear=1;@(negedge clk);clear=0;
  if(draw || c.valid || g.b_act!==0)$fatal(1,"miss failed");
  repeat(4)@(negedge clk);g.boss3_delay=0;pulse;finish_frame;
  n=0;for(i=0;i<512;i=i+1)if(g.b_act[i])n=n+1;
  if(n!=50)$fatal(1,"real phase 5 ring count %d",n);
  $display("PASS dense nonspell %d covered pixels, 7 tones, 2 swaps, real ring %d",visible,n);
  // Force consecutive rings to test late arrivals even under extreme overlap.
  for(j=2;j<=10;j=j+1)begin
   g.boss3_delay=0;pulse;finish_frame;
   if(painted!==j*50*208)$fatal(1,"missing pixels in wave %d: %d",j,painted);
  end
  $display("PASS ten overlapping 50-shot volleys");
  burst(1,60,96);burst(3,179,108);burst(4,0,6);
  $display("PASS nonspells and scatter");$finish;
 end
 initial begin #33000000;$fatal(1,"timeout");end
endmodule
