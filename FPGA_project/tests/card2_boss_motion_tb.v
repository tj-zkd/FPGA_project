`timescale 1ns/1ps
module card2_boss_motion_tb;
 reg clk=0,rst=0;always #5 clk=~clk;
 touhou_core d(.pixel_clk(clk),.reset_n(rst),.scan_x(10'd0),.scan_y(10'd0),.scan_en(1'b0),.scan_vs(1'b0),.i_btn_up(1'b0),.i_btn_down(1'b0),.i_btn_left(1'b0),.i_btn_right(1'b0),.i_btn_start(1'b0),.i_btn_slow(1'b0),.vga_data_pin());
 task tick;begin @(negedge clk);force d.w_frame_pulse=1;@(negedge clk);release d.w_frame_pulse;repeat(12)@(negedge clk);end endtask
 integer i, lx,rx, startx,starty;
 initial begin
  repeat(3)@(negedge clk);rst=1;force d.game_state=0;force d.r_boss_phase=4;force d.r_boss_hp=100;force d.r_hit_flag=0;
  force d.u_card2.u_schedule.enable=0;
  d.r_boss_x=196;d.r_boss_y=43;
  repeat(65)tick;
  if(d.r_boss_x!=196 || d.r_boss_y!=107)$fatal(1,"entry center %d,%d",d.r_boss_x,d.r_boss_y);
  release d.u_card2.u_schedule.enable;
  @(negedge clk);d.u_card2.u_schedule.state=2;d.u_card2.u_schedule.remaining=0;
  repeat(30)tick;
  if(!d.u_card2.emitter_active[2] || !d.u_card2.emitter_active[3])$fatal(1,"seed impact missing");
  lx=$signed(d.u_card2.emitter_x[2])>>>6;rx=$signed(d.u_card2.emitter_x[3])>>>6;
  if(rx-lx<100 || rx-lx>114)$fatal(1,"impact distance %0d",rx-lx);
  startx=d.r_boss_x;starty=d.r_boss_y;
  repeat(185)tick;
  if(d.r_boss_x==startx && d.r_boss_y==starty)$fatal(1,"boss did not move after attack");
  $display("PASS spell 2 entry, impacts %0d/%0d, movement to %0d/%0d",lx,rx,d.r_boss_x,d.r_boss_y);$finish;
 end
 initial begin #10000000;$fatal(1,"timeout");end
endmodule
