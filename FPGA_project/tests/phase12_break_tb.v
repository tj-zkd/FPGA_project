`timescale 1ns/1ps
module phase12_break_tb;
reg clk=0,rst=0;always #5 clk=~clk;
touhou_core d(.pixel_clk(clk),.reset_n(rst),.scan_x(10'd0),.scan_y(10'd0),.scan_en(1'b0),.scan_vs(1'b0),.i_btn_up(1'b0),.i_btn_down(1'b0),.i_btn_left(1'b0),.i_btn_right(1'b0),.i_btn_start(1'b0),.vga_data_pin());
task hit_boss;begin @(negedge clk);d.p_bul_act=1;d.p_bul_x[0]=d.r_boss_x+20;d.p_bul_y[0]=d.r_boss_y+25;force d.w_frame_pulse=1;@(negedge clk);release d.w_frame_pulse;end endtask
initial begin #1;rst=0;#11;rst=1;@(negedge clk);d.game_state=0;d.r_boss_phase=1;d.r_boss_hp=1;d.r_phase_seconds=20;hit_boss;if(d.r_boss_phase!=2||d.r_boss_hp!=100||d.r_phase_seconds!=30)$fatal(1,"first nonspell break");
@(negedge clk);d.r_boss_hp=1;d.r_phase_seconds=20;hit_boss;if(d.r_boss_phase!=3||d.r_boss_hp!=100||d.r_phase_seconds!=30)$fatal(1,"first spell break");
$display("PASS boss HP depletion advances phases 1 and 2 before timeout");$finish;end
endmodule
