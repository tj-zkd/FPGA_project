`timescale 1ns/1ps
module game_tb;
 reg clk=0; always #5 clk=~clk;
 reg rst=0, vs=0, start=0,left=0,right=0,up=0,down=0;
 wire [11:0] rgb;
 touhou_core dut(.pixel_clk(clk),.reset_n(rst),.scan_x(10'd200),.scan_y(10'd200),.scan_en(1'b1),.scan_vs(vs),.i_btn_up(up),.i_btn_down(down),.i_btn_left(left),.i_btn_right(right),.i_btn_start(start),.vga_data_pin(rgb));
 task button;
 begin @(negedge clk);start=1;repeat(5) @(negedge clk);start=0;repeat(5) @(negedge clk);end
 endtask
 task frame;
 begin vs=1; repeat(5) @(negedge clk);vs=0;repeat(220000) @(negedge clk);end
 endtask
 integer oldx;
 initial begin
  repeat(5) @(negedge clk);rst=1;repeat(220000) @(negedge clk);
  if(dut.game_state!==3 || dut.r_lives!==3) $fatal(1,"reset state");
  button;
  if(dut.game_state!==0) $fatal(1,"start");
  oldx=dut.r_player_x;right=1;frame;right=0;
  if(dut.r_player_x<=oldx) $fatal(1,"movement");
  repeat(10) frame;
  if(dut.p_bul_act==0) $fatal(1,"auto shooting");
  button;oldx=dut.r_player_x;right=1;frame;right=0;
  if(!dut.r_pause || dut.r_player_x!=oldx) $fatal(1,"pause");
  button;
  if(dut.r_pause) $fatal(1,"resume");
  force dut.w_hit_pulse=1;repeat(5) @(negedge clk);release dut.w_hit_pulse;frame;
  if(dut.r_lives!=2 || dut.r_inv_cnt==0) $fatal(1,"hit and invulnerability");
  force dut.r_boss_hp=0;frame;release dut.r_boss_hp;
  if(dut.game_state!=2) $fatal(1,"victory");
  button;
  if(dut.game_state!=0 || dut.r_lives!=3 || dut.r_boss_hp!=600) $fatal(1,"restart");
  $display("PASS: reset, start, movement, auto fire, pause/resume, damage, victory, restart");$finish;
 end
 initial begin #100000000;$fatal(1,"timeout");end
endmodule
