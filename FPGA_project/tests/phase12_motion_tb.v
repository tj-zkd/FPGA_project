`timescale 1ns/1ps
module phase12_motion_tb;
reg clk=0,rst=0;always #5 clk=~clk;
touhou_core d(.pixel_clk(clk),.reset_n(rst),.scan_x(10'd0),.scan_y(10'd0),.scan_en(1'b0),.scan_vs(1'b0),.i_btn_up(1'b0),.i_btn_down(1'b0),.i_btn_left(1'b0),.i_btn_right(1'b0),.i_btn_start(1'b0),.vga_data_pin());
task tick;begin @(negedge clk);force d.w_frame_pulse=1;@(negedge clk);release d.w_frame_pulse;repeat(25)@(negedge clk);end endtask
integer f;reg[9:0]mx,my;
initial begin #1;rst=0;#11;rst=1;force d.game_state=0;force d.r_boss_phase=1;force d.r_boss_hp=100;tick;
for(f=1;f<200;f=f+1)tick;if(d.r_boss_y<103||d.r_boss_y>111||d.r_boss_x==196)$fatal(1,"boss1 movement not connected");
@(negedge clk);d.u_boss1_motion.rng_state=16'hb12c;repeat(2)@(negedge clk);force d.r_boss_phase=2;repeat(2)@(negedge clk);if(d.u_card1.random_seed!==16'hb12c)$fatal(1,"rng not transferred %h",d.u_card1.random_seed);
tick;mx=d.r_boss_x;my=d.r_boss_y;for(f=0;f<30;f=f+1)tick;if(d.r_boss_x==mx&&d.r_boss_y==my)$fatal(1,"spell transition lacks movement");for(f=0;f<32;f=f+1)tick;if(d.r_boss_x!=196||d.r_boss_y!=107)$fatal(1,"spell did not centre %0d %0d",d.r_boss_x,d.r_boss_y);
force d.r_boss_phase=4;tick;if(d.r_boss_x!=196||d.r_boss_y!=43)$fatal(1,"phase4 fixed changed");$display("PASS phase1 steering, spell centering, shared RNG, phase4 unchanged");$finish;end
endmodule
