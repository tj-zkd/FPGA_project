`timescale 1ns/1ps
module card7_integration_tb;
 reg clk=0,rst=0,en=0,frame=0,miss=0; reg [9:0] hp=200;
 wire busy,overflow,missed,draw,hit;
 wire start,done;wire [15:0] angle;wire [31:0] result;
 wire [17:0] ax,bx,ay,by;wire [47:0] cx,cy,xp,yp;
 always #5 clk=~clk;
 uart_ps_trig_0 trig(.aclk(clk),.aresetn(rst),.s_axis_phase_tvalid(start),.s_axis_phase_tdata(angle),.m_axis_dout_tvalid(done),.m_axis_dout_tdata(result));
 uart_ps_mac_x_0 mx(.CLK(clk),.A(ax),.B(bx),.C(cx),.P(xp));
 uart_ps_mac_y_0 my(.CLK(clk),.A(ay),.B(by),.C(cy),.P(yp));
 reg [9:0] sx=0,sy=0;
 touhou_core d(.pixel_clk(clk),.reset_n(rst),.textures_ready(1'b0),
 .rot_start(start),.rot_angle(angle),.rot_done(done),.rot_result(result),
 .mac_x_A(ax),.mac_x_B(bx),.mac_x_C(cx),.mac_x_P(xp),
 .mac_y_A(ay),.mac_y_B(by),.mac_y_C(cy),.mac_y_P(yp),
 .scan_x(sx),.scan_y(sy),.scan_en(1'b1),.scan_vs(1'b0),
 .i_btn_up(1'b0),.i_btn_down(1'b0),.i_btn_left(1'b0),.i_btn_right(1'b0),.i_btn_start(1'b0),.i_btn_slow(1'b0));
 reg [31:0] golden[0:5424];
 integer volleys=0,spells=0,misses=0,defeats=0;
 always @(posedge clk)if(d.w_rst_n)begin
  if(d.sound_events[5])volleys=volleys+1;
  if(d.sound_events[2])misses=misses+1;
  if(d.sound_events[3])spells=spells+1;
  if(d.sound_events[4])defeats=defeats+1;
 end
 integer count=0;
 initial $readmemh("expected_trig.mem",golden);
 always @(posedge clk) if(rst && d.trig_wr)begin
  if(d.trig_addr!==count || d.trig_value!==golden[count]) $fatal(1,"mismatch %d: %h vs %h",count,d.trig_value,golden[count]);
  count=count+1;
  if(count==5425)$display("PASS 5425 exact Q14 direction pairs");
 end
 integer i,n,shown,expected_x,expected_y;
 task pulse;begin
  @(negedge clk);force d.w_frame_pulse=1;@(negedge clk);release d.w_frame_pulse;
 end endtask
 initial begin
  repeat(6)@(negedge clk);rst=1;wait(d.trig_ready);repeat(2)@(negedge clk);
  if(count!=5425)$fatal(1,"short table");
  d.game_state=0;d.r_boss_phase=5;d.r_boss_hp=0;
  pulse;
  if(d.r_boss_phase!==6 || d.r_boss_hp!==200)$fatal(1,"final HP");
  d.u_card7.age=93;
  pulse;wait(!d.u_card7.busy);
  if(volleys!==1)$fatal(1,"volley count %d",volleys);
  $display("PASS one sound for complete final volley");
  expected_x=$signed(d.u_card7.bullet_store[0][102:76])>>>13;
  expected_y=$signed(d.u_card7.bullet_store[0][75:49])>>>13;
  pulse;
  if(!d.u_card7.valid)$fatal(1,"frame not committed");
  shown=0;
  for(i=0;i<1024;i=i+1)begin
   sx=expected_x-16+(i%32);sy=expected_y-16+(i/32);
   @(negedge clk);if(d.w_card7_draw===1)shown=shown+1;
  end
  if(shown<100)$fatal(1,"shared VRAM failed %d %d %d",shown,expected_x,expected_y);
  $display("Shared framebuffer visible pixels: %d",shown);
  d.r_hit_flag=1;
  pulse;
  if(d.r_lives!==7 || d.r_inv_cnt!==120 || d.u_card7.active!==0 || d.u_card7.valid!==0 || d.u_gpu_ebul.b_act!==0)$fatal(1,"miss failed");
  for(i=0;i<120;i=i+1)begin
   if(!d.w_player_invincible)$fatal(1,"early invulnerability end");
   force d.w_hit_pulse=1; pulse;release d.w_hit_pulse;
  end
  if(d.w_player_invincible!==0 || d.r_lives!==7 || d.r_hit_flag!==0)$fatal(1,"invulnerability length");
  if(spells!=1 || misses!=1 || defeats!=0)$fatal(1,"events");
  d.r_boss_hp=0;pulse;repeat(5)@(negedge clk);
  if(defeats!=1 || d.game_state!==2)$fatal(1,"defeat");
  d.game_state=0;d.r_boss_phase=1;repeat(4)@(negedge clk);
  for(i=2;i<=6;i=i+1)begin
   d.r_boss_hp=0;pulse;repeat(4)@(negedge clk);
   if(spells!=1+i/2 || d.r_boss_phase!==i)$fatal(1,"spell entry");
  end
  if(misses!=1 || defeats!=1)$fatal(1,"retrigger");
  $display("PASS spell phases 2/4/6, single miss and boss defeat");
  $display("PASS phase entry, shared VRAM and 120 frame invulnerability");$finish;
 end
 initial begin #20000000;$fatal(1,"timeout");end
endmodule
