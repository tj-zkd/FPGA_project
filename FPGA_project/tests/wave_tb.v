`timescale 1ns/1ps
module wave_tb;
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
 reg [2:0] expect0[0:172031],expect1[0:172031];
 integer f,addr,writes,total,peak,late,idx;
 reg [2:0] expected;
 reg [8:0] slot;
 reg [19:0] ox,oy;
 // Record each active slot at the beginning of its stamp. Compare the subsequent
 // display scan to the independently captured stream of covered pixels.
 always @(negedge clk)if(g.state==4 && g.px_cnt==0 && g.b_act[g.ptr])begin
    ox=g.b_x;oy=g.b_y;slot=g.ptr;
    if(slot>=400)late=late+1;
 end
 always @(posedge clk)if(valid)begin
    if(sx>=384 || sy>=448 || level===0 || ^level===1'bx)$fatal(1,"invalid stamp");
    if(c.bank) expect0[sy*384+sx]=level;
    else expect1[sy*384+sx]=level;
    writes=writes+1;
 end
 initial begin
  repeat(4)@(negedge clk);rst=1;repeat(4)@(negedge clk);
  g.boss3_delay=0;g.boss3_ring_count=10;
  peak=0;late=0;total=0;
  for(f=0;f<103;f=f+1)begin
   pulse;
   writes=0;
   for(i=0;i<172032;i=i+1)begin
    if(c.bank)expect0[i]=0;else expect1[i]=0;
   end
   // Exercise alternating scan directions so the checker sees reads
   // during clear, update, and both early and late slots of the draw pass.
   if(f>0)for(i=0;i<172032;i=i+1)begin
    addr=f[0]?i:172031-i;
    x=32+addr%384;y=16+addr/384;
    expected=c.bank?expect1[addr]:expect0[addr];
    @(negedge clk);
    if(c.full_pixel!==expected || draw!==(expected!=0))$fatal(1,"frame %d addr %d bank %d expected %d actual %d",f,addr,c.bank,expected,c.full_pixel);
    if(draw && (color===0 || ^color===1'bx))$fatal(1,"black pixel");
   end
   finish_frame;
   n=0;for(i=0;i<512;i=i+1)if(g.b_act[i])n=n+1;
   if(n>peak)peak=n;
   total=total+writes;
   if(f%10==0)$display("frame=%0d live=%0d pixels=%0d",f,n,writes);
  end
  if(late==0 || g.boss3_ring!==0)$fatal(1,"late waves not reached");
  $display("PASS 10 rings at 10-frame cadence, peak=%d late=%d writes=%d",peak,late,total);
  $finish;
 end
 initial begin #240000000;$fatal(1,"timeout");end
endmodule
