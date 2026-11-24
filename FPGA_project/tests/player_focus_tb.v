`timescale 1ns/1ps
module player_focus_tb;
 reg clk=0; always #5 clk=~clk;
 reg reset_n=0, vs=0, up=0, down=0, left=0, right=0, slow=0;
 reg [9:0] x=0,y=0;
 wire [11:0] rgb;
 touhou_core dut(.pixel_clk(clk),.reset_n(reset_n),.scan_x(x),.scan_y(y),.scan_en(1'b1),.scan_vs(vs),
 .i_btn_up(up),.i_btn_down(down),.i_btn_left(left),.i_btn_right(right),.i_btn_start(1'b0),.i_btn_slow(slow),.vga_data_pin(rgb));
 task frame; begin
  @(negedge clk);vs=1; repeat(4) @(negedge clk);vs=0;repeat(4) @(negedge clk);
 end endtask
 initial begin
  repeat(4) @(negedge clk);reset_n=1;force dut.game_state=0;force dut.r_hit_flag=0;
  right=1;frame(); if(dut.r_player_x!=212) $fatal(1,"normal movement");
  slow=1;frame(); if(dut.r_player_x!=214) $fatal(1,"slow movement");
  up=1; repeat(10) frame();
  if(dut.r_player_x!=228 || dut.r_player_y!=385) $fatal(1,"diagonal fractional movement %d %d",dut.r_player_x,dut.r_player_y);
  right=0;up=0;x=dut.r_player_x+14;y=dut.r_player_y+23;repeat(8) @(negedge clk);
  if(rgb!==12'hfff || !dut.r_focus_center[3]) $fatal(1,"marker center");
  x=x+3; repeat(8) @(negedge clk);if(rgb!==12'hf44) $fatal(1,"marker ring");
  slow=0;repeat(8) @(negedge clk);if(dut.r_focus_center[3] || dut.r_focus_ring[3]) $fatal(1,"marker release");
  left=1;right=1; x=dut.r_player_x; frame();if(dut.r_player_x!=x) $fatal(1,"opposite directions");
  $display("PASS: focus movement, diagonal accumulation, center/ring rendering, release, opposite directions");$finish;
 end
endmodule
